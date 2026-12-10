use flutter_rust_bridge::frb;

use crate::core::paths;

/// 文件/目录节点，供前端 File Tree 懒加载。
///
/// 一个节点表示文件系统里的一项；`is_dir` 为 true 时前端应允许展开，
/// 展开时再调 [read_dir_once] 拿子项，避免一次性递归整棵树。
#[derive(Debug, Clone)]
pub struct FileNode {
    pub name: String,
    pub path: String,
    pub is_dir: bool,
    pub size: u64,
    pub modified_ms: i64,
}

/// 读取指定目录的第一层子项（懒加载）。
///
/// - 自动过滤 [paths::IGNORED] 里列出的名字（`.git`/`target`/`build`/...）
/// - 目录在前、文件在后，各自按大小写无关字典序排列
/// - 单个条目读权限失败时跳过而不中断整个目录
#[frb(sync)]
pub fn read_dir_once(path: String) -> Result<Vec<FileNode>, String> {
    let entries = std::fs::read_dir(&path).map_err(|e| format!("read_dir({path}): {e}"))?;

    let mut dirs: Vec<FileNode> = Vec::new();
    let mut files: Vec<FileNode> = Vec::new();

    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().to_string();
        if paths::is_ignored(&name) {
            continue;
        }
        let file_type = match entry.file_type() {
            Ok(t) => t,
            Err(_) => continue,
        };
        let node_path = entry.path().to_string_lossy().to_string();
        let (size, modified_ms) = match entry.metadata() {
            Ok(md) => {
                let modified_ms = md
                    .modified()
                    .ok()
                    .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                    .map(|d| d.as_millis() as i64)
                    .unwrap_or(0);
                (md.len(), modified_ms)
            }
            Err(_) => (0, 0),
        };
        let node = FileNode {
            name,
            path: node_path,
            is_dir: file_type.is_dir(),
            size,
            modified_ms,
        };
        if file_type.is_dir() {
            dirs.push(node);
        } else {
            files.push(node);
        }
    }

    let cmp = |a: &FileNode, b: &FileNode| a.name.to_lowercase().cmp(&b.name.to_lowercase());
    dirs.sort_by(cmp);
    files.sort_by(cmp);
    dirs.extend(files);
    Ok(dirs)
}

/// 路径是否存在（文件或目录）。
#[frb(sync)]
pub fn file_exists(path: String) -> bool {
    std::path::Path::new(&path).exists()
}

/// 读取文本文件前 `max_bytes` 字节；UTF-8 非法字节按 U+FFFD 替换。
///
/// M2 编辑器 preview / 快速 peek 使用；M1 仅暴露 API。
#[frb(sync)]
pub fn read_text_head(path: String, max_bytes: u32) -> Result<String, String> {
    use std::io::Read;
    let cap = (max_bytes as usize).min(1024 * 1024); // 硬上限 1MB，防误用
    let mut f = std::fs::File::open(&path).map_err(|e| format!("open({path}): {e}"))?;
    let mut buf = vec![0u8; cap];
    let n = f.read(&mut buf).map_err(|e| format!("read: {e}"))?;
    buf.truncate(n);
    Ok(String::from_utf8_lossy(&buf).into_owned())
}

/// 将文本以 UTF-8 覆盖写入 `path`（不存在则创建，父目录自动建）。
///
/// M2 编辑器保存使用；整文件覆盖写，不做并发冲突检测（后续可加 mtime 校验）。
#[frb(sync)]
pub fn write_text(path: String, content: String) -> Result<(), String> {
    let p = std::path::Path::new(&path);
    if let Some(parent) = p.parent() {
        if !parent.as_os_str().is_empty() {
            std::fs::create_dir_all(parent)
                .map_err(|e| format!("mkdir({}): {e}", parent.display()))?;
        }
    }
    std::fs::write(p, content.as_bytes()).map_err(|e| format!("write({path}): {e}"))
}

/// 在 `path` 创建一个空文件。已存在则报错（不覆盖已有内容）。
///
/// 项目视图 New File 使用；父目录不存在时自动补建。
#[frb(sync)]
pub fn create_file(path: String) -> Result<(), String> {
    use std::fs::OpenOptions;
    let p = std::path::Path::new(&path);
    if let Some(parent) = p.parent() {
        if !parent.as_os_str().is_empty() && !parent.exists() {
            std::fs::create_dir_all(parent)
                .map_err(|e| format!("mkdir({}): {e}", parent.display()))?;
        }
    }
    OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(p)
        .map_err(|e| format!("create_file({path}): {e}"))?;
    Ok(())
}

/// 在 `path` 创建一个单层目录。已存在或父目录缺失则报错。
///
/// 项目视图 New Folder 使用（目标父目录必然已存在）。
#[frb(sync)]
pub fn create_dir(path: String) -> Result<(), String> {
    std::fs::create_dir(&path).map_err(|e| format!("create_dir({path}): {e}"))
}

/// 删除文件或目录。目录**递归**删除；符号链接只删链接本身，不跟随目标。
///
/// 项目视图 Delete 使用；调用方负责在 UI 层弹确认框。
#[frb(sync)]
pub fn delete_path(path: String) -> Result<(), String> {
    let p = std::path::Path::new(&path);
    // symlink_metadata 不跟随链接：符号链接的 is_dir() 为 false，走 remove_file。
    let md = std::fs::symlink_metadata(p).map_err(|e| format!("stat({path}): {e}"))?;
    if md.is_dir() {
        std::fs::remove_dir_all(p).map_err(|e| format!("remove_dir_all({path}): {e}"))
    } else {
        std::fs::remove_file(p).map_err(|e| format!("remove_file({path}): {e}"))
    }
}

/// 重命名 / 移动：`from` → `to`（调用方算好完整新路径，通常同目录改末段）。
///
/// 目标已存在则报错，避免静默覆盖。
#[frb(sync)]
pub fn rename_path(from: String, to: String) -> Result<(), String> {
    if std::path::Path::new(&to).exists() {
        return Err(format!("rename target already exists: {to}"));
    }
    std::fs::rename(&from, &to).map_err(|e| format!("rename({from} -> {to}): {e}"))
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;

    fn p(tmp: &TempDir, sub: &str) -> String {
        tmp.path().join(sub).to_string_lossy().into_owned()
    }

    #[test]
    fn read_dir_once_errors_on_missing_path() {
        let r = read_dir_once("/definitely/not/a/path/xyz".into());
        assert!(r.is_err(), "expected Err for nonexistent path, got {r:?}");
    }

    #[test]
    fn read_dir_once_errors_on_non_dir() {
        let tmp = TempDir::new().unwrap();
        std::fs::write(p(&tmp, "file.txt"), b"hello").unwrap();
        let r = read_dir_once(p(&tmp, "file.txt"));
        assert!(r.is_err(), "expected Err for non-dir path");
    }

    #[test]
    fn read_dir_once_filters_ignored_names() {
        let tmp = TempDir::new().unwrap();
        std::fs::create_dir(p(&tmp, ".git")).unwrap();
        std::fs::create_dir(p(&tmp, "target")).unwrap();
        std::fs::create_dir(p(&tmp, "src")).unwrap();
        std::fs::write(p(&tmp, "Cargo.toml"), b"").unwrap();
        let nodes = read_dir_once(tmp.path().to_string_lossy().into_owned()).unwrap();
        let names: Vec<&str> = nodes.iter().map(|n| n.name.as_str()).collect();
        assert!(!names.contains(&".git"), ".git should be filtered");
        assert!(!names.contains(&"target"), "target should be filtered");
        assert!(names.contains(&"src"));
        assert!(names.contains(&"Cargo.toml"));
    }

    #[test]
    fn read_dir_once_sorts_dirs_before_files() {
        let tmp = TempDir::new().unwrap();
        std::fs::create_dir(p(&tmp, "zeta")).unwrap();
        std::fs::create_dir(p(&tmp, "beta")).unwrap();
        std::fs::write(p(&tmp, "alpha.txt"), b"a").unwrap();
        let nodes = read_dir_once(tmp.path().to_string_lossy().into_owned()).unwrap();
        let names: Vec<&str> = nodes.iter().map(|n| n.name.as_str()).collect();
        assert_eq!(names, vec!["beta", "zeta", "alpha.txt"]);
        assert!(nodes[0].is_dir && nodes[1].is_dir);
        assert!(!nodes[2].is_dir);
    }

    #[test]
    fn read_dir_once_returns_empty_for_empty_dir() {
        let tmp = TempDir::new().unwrap();
        let nodes = read_dir_once(tmp.path().to_string_lossy().into_owned()).unwrap();
        assert!(nodes.is_empty());
    }

    #[test]
    fn file_exists_matches_real_fs() {
        let tmp = TempDir::new().unwrap();
        std::fs::write(p(&tmp, "a.txt"), b"hi").unwrap();
        assert!(file_exists(p(&tmp, "a.txt")));
        assert!(!file_exists(p(&tmp, "missing.txt")));
    }

    #[test]
    fn read_text_head_truncates_at_max_bytes() {
        let tmp = TempDir::new().unwrap();
        std::fs::write(p(&tmp, "a.txt"), b"0123456789").unwrap();
        let s = read_text_head(p(&tmp, "a.txt"), 5).unwrap();
        assert_eq!(s, "01234");
    }

    #[test]
    fn read_text_head_caps_request_at_1mb() {
        let tmp = TempDir::new().unwrap();
        std::fs::write(p(&tmp, "big.bin"), vec![b'x'; 2 * 1024 * 1024]).unwrap();
        let s = read_text_head(p(&tmp, "big.bin"), 10 * 1024 * 1024).unwrap();
        assert_eq!(
            s.len(),
            1024 * 1024,
            "should cap to 1MB even if request is larger"
        );
    }

    /// 对真实磁盘布局（fixtures/hello-dart）验证忽略规则。
    /// 路径相对 crate 根（rust/）拼绝对路径，不依赖测试进程 CWD。
    #[test]
    fn read_dir_once_filters_ignored_in_real_fixture() {
        let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../fixtures/hello-dart");
        if !root.is_dir() {
            // fixture 未就位时跳过而非失败，避免 clone 不完整直接红。
            eprintln!("skip: fixture not found at {}", root.display());
            return;
        }
        let nodes = read_dir_once(root.to_string_lossy().into_owned()).unwrap();
        let names: Vec<&str> = nodes.iter().map(|n| n.name.as_str()).collect();
        assert!(names.contains(&"lib"), "lib should be present: {names:?}");
        assert!(names.contains(&"pubspec.yaml"));
        assert!(!names.contains(&".git"), ".git must be filtered");
        assert!(!names.contains(&"target"), "target must be filtered");
        assert!(
            !names.contains(&".dart_tool"),
            ".dart_tool must be filtered"
        );
    }

    #[test]
    fn write_text_creates_and_overwrites() {
        let tmp = TempDir::new().unwrap();
        let file = p(&tmp, "a/b.txt");

        // 父目录不存在时自动创建，写入后回读一致。
        write_text(file.clone(), "hello".into()).unwrap();
        assert_eq!(read_text_head(file.clone(), 100).unwrap(), "hello");

        // 覆盖写。
        write_text(file.clone(), "world".into()).unwrap();
        assert_eq!(read_text_head(file, 100).unwrap(), "world");
    }

    #[test]
    fn create_file_makes_empty_file_and_errors_on_existing() {
        let tmp = TempDir::new().unwrap();
        let f = p(&tmp, "a/new.txt");
        create_file(f.clone()).unwrap();
        assert!(file_exists(f.clone()));
        assert_eq!(read_text_head(f.clone(), 10).unwrap(), "");
        // 已存在再建应报错，不覆盖。
        assert!(
            create_file(f).is_err(),
            "create_file on existing must error"
        );
    }

    #[test]
    fn create_dir_makes_dir_and_errors_on_existing() {
        let tmp = TempDir::new().unwrap();
        let d = p(&tmp, "sub");
        create_dir(d.clone()).unwrap();
        assert!(std::path::Path::new(&d).is_dir());
        assert!(create_dir(d).is_err(), "create_dir on existing must error");
    }

    #[test]
    fn delete_removes_file() {
        let tmp = TempDir::new().unwrap();
        let f = p(&tmp, "gone.txt");
        std::fs::write(&f, b"x").unwrap();
        delete_path(f.clone()).unwrap();
        assert!(!file_exists(f));
    }

    #[test]
    fn delete_removes_dir_recursively() {
        let tmp = TempDir::new().unwrap();
        std::fs::create_dir_all(p(&tmp, "tree/inner")).unwrap();
        std::fs::write(p(&tmp, "tree/inner/a.txt"), b"1").unwrap();
        std::fs::write(p(&tmp, "tree/b.txt"), b"2").unwrap();
        delete_path(p(&tmp, "tree")).unwrap();
        assert!(!std::path::Path::new(&p(&tmp, "tree")).exists());
    }

    #[test]
    fn rename_moves_within_dir() {
        let tmp = TempDir::new().unwrap();
        let from = p(&tmp, "old.txt");
        let to = p(&tmp, "new.txt");
        std::fs::write(&from, b"hi").unwrap();
        rename_path(from.clone(), to.clone()).unwrap();
        assert!(!file_exists(from));
        assert_eq!(read_text_head(to, 10).unwrap(), "hi");
    }

    #[test]
    fn rename_errors_when_target_exists() {
        let tmp = TempDir::new().unwrap();
        let from = p(&tmp, "a.txt");
        let to = p(&tmp, "b.txt");
        std::fs::write(&from, b"a").unwrap();
        std::fs::write(&to, b"b").unwrap();
        assert!(rename_path(from.clone(), to.clone()).is_err());
        // 失败不应破坏源文件。
        assert!(file_exists(from));
    }
}
