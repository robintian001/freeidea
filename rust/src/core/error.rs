use thiserror::Error;

/// IDE 内部通用错误类型。
///
/// 目前 M1 只在非 FFI 路径（`core`、未来的 `psi`/`index`）里使用；
/// FFI 边界依旧用 `Result<T, String>`，通过 `From<IdeError> for String` 转换。
#[derive(Debug, Error)]
pub enum IdeError {
    #[error("io: {0}")]
    Io(#[from] std::io::Error),

    #[error("{context}: {reason}")]
    Wrapped { context: String, reason: String },

    #[error("{0}")]
    Other(String),
}

impl IdeError {
    pub fn wrap(context: impl Into<String>, reason: impl std::fmt::Display) -> Self {
        Self::Wrapped {
            context: context.into(),
            reason: reason.to_string(),
        }
    }
}

impl From<IdeError> for String {
    fn from(e: IdeError) -> String {
        e.to_string()
    }
}
