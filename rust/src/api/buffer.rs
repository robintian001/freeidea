//! 文本缓冲的 FFI 边界（M2 step-2）。
//!
//! 约定（AGENTS.md）：
//! - 坐标一律 UTF-16 `(line, col)`，参数展平为 `u32` 以便 Dart 直接传 `int`；
//! - 大文本不进参数/返回值：编辑只传变更区间 + 替换文本，读文本走 [buffer_get_range]；
//! - 缓冲生命周期用 `BufferId`（i64）句柄，Rust 侧全局注册表持有，Dart 不再解析路径。

use flutter_rust_bridge::frb;

use crate::buffer::{self, EditInfo};
use crate::core::text::TextPos;

/// 一次编辑的元信息，供 Dart 编辑器控制器镜像同一操作。
pub struct BufferEditMeta {
    pub start_line: u32,
    pub start_col: u32,
    pub old_end_line: u32,
    pub old_end_col: u32,
    pub new_text: String,
    pub new_end_line: u32,
    pub new_end_col: u32,
    pub dirty: bool,
    pub can_undo: bool,
    pub can_redo: bool,
}

impl From<EditInfo> for BufferEditMeta {
    fn from(i: EditInfo) -> Self {
        Self {
            start_line: i.start.line,
            start_col: i.start.col,
            old_end_line: i.old_end.line,
            old_end_col: i.old_end.col,
            new_text: i.new_text,
            new_end_line: i.new_end.line,
            new_end_col: i.new_end.col,
            dirty: i.dirty,
            can_undo: i.can_undo,
            can_redo: i.can_redo,
        }
    }
}

const fn pos(line: u32, col: u32) -> TextPos {
    TextPos { line, col }
}

/// 打开文件为缓冲，返回 BufferId。
#[frb(sync)]
pub fn buffer_open(path: String) -> Result<i64, String> {
    buffer::open(&path).map_err(|e| e.to_string())
}

/// 关闭缓冲；返回是否确实关闭了一个。
#[frb(sync)]
pub fn buffer_close(id: i64) -> bool {
    buffer::close(id)
}

/// 读取整份文本（仅供初次装载 / 小文件；常规读取优先用 [buffer_get_range]）。
#[frb(sync)]
pub fn buffer_get_text(id: i64) -> Result<String, String> {
    buffer::get_text(id).map_err(|e| e.to_string())
}

/// 读取 `[start, end)` 区间文本（UTF-16 坐标，起止自动排序夹取）。
#[frb(sync)]
pub fn buffer_get_range(
    id: i64,
    start_line: u32,
    start_col: u32,
    end_line: u32,
    end_col: u32,
) -> Result<String, String> {
    buffer::get_range(id, pos(start_line, start_col), pos(end_line, end_col))
        .map_err(|e| e.to_string())
}

/// 用 `new_text` 替换 `[start, end)`，返回编辑元信息。
#[frb(sync)]
pub fn buffer_edit(
    id: i64,
    start_line: u32,
    start_col: u32,
    end_line: u32,
    end_col: u32,
    new_text: String,
) -> Result<BufferEditMeta, String> {
    buffer::edit(
        id,
        pos(start_line, start_col),
        pos(end_line, end_col),
        &new_text,
    )
    .map(BufferEditMeta::from)
    .map_err(|e| e.to_string())
}

/// 撤销；无可撤销时返回 `null`。
#[frb(sync)]
pub fn buffer_undo(id: i64) -> Result<Option<BufferEditMeta>, String> {
    buffer::undo(id)
        .map(|o| o.map(BufferEditMeta::from))
        .map_err(|e| e.to_string())
}

/// 重做；无可重做时返回 `null`。
#[frb(sync)]
pub fn buffer_redo(id: i64) -> Result<Option<BufferEditMeta>, String> {
    buffer::redo(id)
        .map(|o| o.map(BufferEditMeta::from))
        .map_err(|e| e.to_string())
}

/// 当前行数（>= 1）。
#[frb(sync)]
pub fn buffer_line_count(id: i64) -> Result<u32, String> {
    buffer::get_line_count(id).map_err(|e| e.to_string())
}

/// 是否有未保存改动。
#[frb(sync)]
pub fn buffer_is_dirty(id: i64) -> Result<bool, String> {
    buffer::is_dirty(id).map_err(|e| e.to_string())
}

/// 落盘后清除 dirty 标记（写文件由上层调用 fs 完成，这里仅重置状态）。
#[frb(sync)]
pub fn buffer_mark_saved(id: i64) -> Result<(), String> {
    buffer::mark_saved(id).map_err(|e| e.to_string())
}

/// 缓冲关联的文件路径。
#[frb(sync)]
pub fn buffer_path(id: i64) -> Result<String, String> {
    buffer::path_of(id).map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;

    fn write_fixture(tmp: &TempDir, name: &str, content: &str) -> String {
        let path = tmp.path().join(name);
        std::fs::write(&path, content).unwrap();
        path.to_string_lossy().into_owned()
    }

    #[test]
    fn open_read_edit_undo_roundtrip_via_ffi() {
        let tmp = TempDir::new().unwrap();
        let path = write_fixture(&tmp, "a.txt", "hello world");

        let id = buffer_open(path.clone()).unwrap();
        assert_eq!(buffer_get_text(id).unwrap(), "hello world");
        assert_eq!(buffer_line_count(id).unwrap(), 1);
        assert!(!buffer_is_dirty(id).unwrap());
        assert_eq!(buffer_path(id).unwrap(), path);

        // 替换 "world" → "rust"
        let meta = buffer_edit(id, 0, 6, 0, 11, "rust".into()).unwrap();
        assert_eq!(meta.new_end_col, 10);
        assert!(meta.dirty && meta.can_undo && !meta.can_redo);
        assert_eq!(buffer_get_text(id).unwrap(), "hello rust");

        // undo 还原
        let u = buffer_undo(id).unwrap().unwrap();
        assert_eq!(u.new_text, "world");
        assert_eq!(buffer_get_text(id).unwrap(), "hello world");

        // redo 回到 "hello rust"
        buffer_redo(id).unwrap().unwrap();
        assert_eq!(buffer_get_text(id).unwrap(), "hello rust");

        assert!(buffer_close(id));
        assert!(!buffer_close(id), "二次 close 应为 false");
        // 关闭后再读应报错
        assert!(buffer_get_text(id).is_err());
    }

    #[test]
    fn multiline_edit_and_range_read() {
        let tmp = TempDir::new().unwrap();
        let path = write_fixture(&tmp, "m.txt", "l1\nl2\nl3\n");
        let id = buffer_open(path).unwrap();
        assert_eq!(buffer_line_count(id).unwrap(), 4, "末尾换行算一个空行");

        // 读第 1 行整行
        assert_eq!(buffer_get_range(id, 1, 0, 1, 2).unwrap(), "l2");
        // 在行 1 末尾插入 "\nX" → 变成 l1 / l2X / l3
        buffer_edit(id, 1, 2, 1, 2, "\nX".into()).unwrap();
        assert_eq!(buffer_get_text(id).unwrap(), "l1\nl2\nX\nl3\n");
        buffer_undo(id).unwrap().unwrap();
        assert_eq!(buffer_get_text(id).unwrap(), "l1\nl2\nl3\n");
    }

    #[test]
    fn unknown_id_errors() {
        assert!(buffer_get_text(999_999).is_err());
        assert!(buffer_edit(999_999, 0, 0, 0, 0, "x".into()).is_err());
    }

    #[test]
    fn open_missing_file_errors() {
        assert!(buffer_open("/definitely/not/here/xyz.txt".into()).is_err());
    }
}
