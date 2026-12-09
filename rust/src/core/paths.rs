/// File Tree 与索引器默认忽略的目录/文件名（按 basename 精确匹配）。
///
/// M4 索引器与 M6 VCS 面板共享同一份规则；未来接入 `.gitignore` 时在此处叠加。
pub const IGNORED: &[&str] = &[
    ".git",
    ".github",
    ".idea",
    ".dart_tool",
    ".runlog",
    ".widget_preview",
    ".pub-cache",
    "target",
    "build",
    "node_modules",
    "__pycache__",
    ".next",
];

/// 判断给定 basename 是否命中忽略规则。
pub fn is_ignored(name: &str) -> bool {
    IGNORED.iter().any(|&i| i == name)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ignores_known_dirs() {
        assert!(is_ignored(".git"));
        assert!(is_ignored("target"));
        assert!(is_ignored("build"));
    }

    #[test]
    fn does_not_ignore_sources() {
        assert!(!is_ignored("src"));
        assert!(!is_ignored("main.dart"));
        assert!(!is_ignored("Cargo.toml"));
    }
}
