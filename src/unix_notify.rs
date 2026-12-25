use crate::{
    i18n::Language,
    model::{Access, Action},
};
#[path = "notify/content.rs"]
mod content;
#[path = "notify/unix.rs"]
mod unix;
#[cfg(target_os = "macos")]
pub use unix::native_status;
pub use unix::{ensure_identity, notify_access, notify_message};

pub fn content_for_test(
    access: &Access,
    action: Action,
    lang: Language,
    detailed: bool,
) -> (String, String) {
    content::access_content_with_mode(access, action, lang, detailed)
}
