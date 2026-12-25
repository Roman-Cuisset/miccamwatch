use crate::{
    i18n::Language,
    model::{Access, Action, Risk},
};

/// Common localized content; platform delivery adapters do not interpret risk.
pub(super) fn access_content(access: &Access, action: Action, lang: Language) -> (String, String) {
    let detailed = crate::settings::Settings::load()
        .map(|s| s.detailed_notifications)
        .unwrap_or(false);
    access_content_with_mode(access, action, lang, detailed)
}

/// Renders either crisp human-friendly copy (default simple mode) or full
/// technical metadata (detailed mode: PID, parent, risk, confidence, signature).
pub(crate) fn access_content_with_mode(
    access: &Access,
    action: Action,
    lang: Language,
    detailed: bool,
) -> (String, String) {
    if !detailed {
        return simple_access_content(access, action, lang);
    }
    let title = lang.toast_title(action, access.resource);
    let pid = access
        .pid
        .map(|value| format!("PID {value}"))
        .unwrap_or_else(|| "PID ?".to_owned());
    let mut body = vec![
        format!("{} ({pid})", access.application),
        format!(
            "{}: {} | {}: {}",
            match lang {
                Language::Fr => "risque",
                Language::De => "Risiko",
                Language::Es => "riesgo",
                Language::Ja => "リスク",
                Language::Zh => "风险",
                Language::Ru => "риск",
                Language::En => "risk",
            },
            lang.risk_str(access.risk),
            match lang {
                Language::Fr => "confiance",
                Language::De => "Vertrauen",
                Language::Es => "confianza",
                Language::Ja => "信頼度",
                Language::Zh => "可信度",
                Language::Ru => "достоверность",
                Language::En => "confidence",
            },
            match (lang, access.confidence) {
                (Language::Fr, crate::model::Confidence::High) => "haute",
                (Language::Fr, crate::model::Confidence::Medium) => "moyenne",
                (Language::Fr, crate::model::Confidence::Low) => "basse",
                (Language::De, crate::model::Confidence::High) => "hoch",
                (Language::De, crate::model::Confidence::Medium) => "mittel",
                (Language::De, crate::model::Confidence::Low) => "niedrig",
                (Language::Es, crate::model::Confidence::High) => "alta",
                (Language::Es, crate::model::Confidence::Medium) => "media",
                (Language::Es, crate::model::Confidence::Low) => "baja",
                (Language::Ja, crate::model::Confidence::High) => "高",
                (Language::Ja, crate::model::Confidence::Medium) => "中",
                (Language::Ja, crate::model::Confidence::Low) => "低",
                (Language::Zh, crate::model::Confidence::High) => "高",
                (Language::Zh, crate::model::Confidence::Medium) => "中",
                (Language::Zh, crate::model::Confidence::Low) => "低",
                (Language::Ru, crate::model::Confidence::High) => "высокая",
                (Language::Ru, crate::model::Confidence::Medium) => "средняя",
                (Language::Ru, crate::model::Confidence::Low) => "низкая",
                (Language::En, crate::model::Confidence::High) => "high",
                (Language::En, crate::model::Confidence::Medium) => "medium",
                (Language::En, crate::model::Confidence::Low) => "low",
            }
        ),
    ];
    if let (Some(parent_pid), Some(parent_name)) = (access.parent_pid, &access.parent_name) {
        body.push(format!(
            "{} {parent_name} ({parent_pid})",
            lang.parent_label()
        ));
    }
    if access.risk == Risk::Blocked {
        #[cfg(windows)]
        body.push(match lang {
            Language::Fr => "Permission refusée par Windows.".to_owned(),
            Language::De => "Windows-Berechtigung verweigert.".to_owned(),
            Language::Es => "Permiso denegado por Windows.".to_owned(),
            Language::Ja => "Windowsにより権限が拒否されました。".to_owned(),
            Language::Zh => "Windows权限已被拒绝。".to_owned(),
            Language::Ru => "Разрешение Windows отклонено.".to_owned(),
            Language::En => "Windows permission is denied.".to_owned(),
        });
        #[cfg(unix)]
        body.push(match lang {
            Language::Fr => "Accès évalué comme bloqué.".to_owned(),
            Language::De => "Zugriff als blockiert eingestuft.".to_owned(),
            Language::Es => "Acceso evaluado como bloqueado.".to_owned(),
            Language::Ja => "アクセスはブロック対象と評価されました。".to_owned(),
            Language::Zh => "访问被评估为已阻止。".to_owned(),
            Language::Ru => "Доступ оценён как заблокированный.".to_owned(),
            Language::En => "Access assessed as blocked.".to_owned(),
        });
    } else if access.risk == Risk::Suspicious {
        body.push(match lang {
            Language::Fr => "Plusieurs signaux suspects détectés.".to_owned(),
            Language::De => "Mehrere verdächtige Signale erkannt.".to_owned(),
            Language::Es => "Se detectaron múltiples señales sospechosas.".to_owned(),
            Language::Ja => "複数の不審なシグナルが検出されました。".to_owned(),
            Language::Zh => "检测到多个可疑信号。".to_owned(),
            Language::Ru => "Обнаружено несколько подозрительных сигналов.".to_owned(),
            Language::En => "Multiple suspicious signals detected.".to_owned(),
        });
    }
    #[cfg(unix)]
    if let Some(error) = access
        .signature
        .as_ref()
        .and_then(|signature| signature.error.as_deref())
    {
        body.push(format!("{} signature: {error}", lang.evidence_label()));
    }
    (title, body.join(" | "))
}

fn simple_access_content(access: &Access, action: Action, lang: Language) -> (String, String) {
    use crate::model::Resource;
    let unattributed = crate::app_names::is_unattributed(&access.application);
    let app = if unattributed {
        match lang {
            Language::Fr => "Une application non identifiée",
            Language::De => "Eine nicht identifizierte Anwendung",
            Language::Es => "Una aplicación no identificada",
            Language::Ja => "不明なアプリ",
            Language::Zh => "未识别的应用",
            Language::Ru => "Неопределённое приложение",
            Language::En => "An unidentified application",
        }
        .to_owned()
    } else {
        crate::app_names::friendly_app_name(&access.application)
    };
    let is_mic = access.resource == Resource::Microphone;
    let title = match (lang, action, is_mic) {
        (Language::Fr, Action::Start, true) => "Microphone en cours d’utilisation",
        (Language::Fr, Action::Start, false) => "Caméra en cours d’utilisation",
        (Language::Fr, Action::Stop, true) => "Microphone libéré",
        (Language::Fr, Action::Stop, false) => "Caméra libérée",
        (Language::Fr, Action::Update, true) => "Microphone utilisé",
        (Language::Fr, Action::Update, false) => "Caméra utilisée",

        (Language::De, Action::Start, true) => "Mikrofon wird verwendet",
        (Language::De, Action::Start, false) => "Kamera wird verwendet",
        (Language::De, Action::Stop, true) => "Mikrofon freigegeben",
        (Language::De, Action::Stop, false) => "Kamera freigegeben",
        (Language::De, Action::Update, true) => "Mikrofon aktiv",
        (Language::De, Action::Update, false) => "Kamera aktiv",

        (Language::Es, Action::Start, true) => "Micrófono en uso",
        (Language::Es, Action::Start, false) => "Cámara en uso",
        (Language::Es, Action::Stop, true) => "Micrófono liberado",
        (Language::Es, Action::Stop, false) => "Cámara liberada",
        (Language::Es, Action::Update, true) => "Micrófono activo",
        (Language::Es, Action::Update, false) => "Cámara activa",

        (Language::Ja, Action::Start, true) => "マイクを使用中",
        (Language::Ja, Action::Start, false) => "カメラを使用中",
        (Language::Ja, Action::Stop, true) => "マイクの使用終了",
        (Language::Ja, Action::Stop, false) => "カメラの使用終了",
        (Language::Ja, Action::Update, true) => "マイクを使用中",
        (Language::Ja, Action::Update, false) => "カメラを使用中",

        (Language::Zh, Action::Start, true) => "麦克风正在使用",
        (Language::Zh, Action::Start, false) => "摄像头正在使用",
        (Language::Zh, Action::Stop, true) => "麦克风已释放",
        (Language::Zh, Action::Stop, false) => "摄像头已释放",
        (Language::Zh, Action::Update, true) => "麦克风使用中",
        (Language::Zh, Action::Update, false) => "摄像头使用中",

        (Language::Ru, Action::Start, true) => "Микрофон используется",
        (Language::Ru, Action::Start, false) => "Камера используется",
        (Language::Ru, Action::Stop, true) => "Микрофон освобождён",
        (Language::Ru, Action::Stop, false) => "Камера освобождена",
        (Language::Ru, Action::Update, true) => "Микрофон используется",
        (Language::Ru, Action::Update, false) => "Камера используется",

        (Language::En, Action::Start, true) => "Microphone in use",
        (Language::En, Action::Start, false) => "Camera in use",
        (Language::En, Action::Stop, true) => "Microphone released",
        (Language::En, Action::Stop, false) => "Camera released",
        (Language::En, Action::Update, true) => "Microphone active",
        (Language::En, Action::Update, false) => "Camera active",
    }
    .to_owned();

    let body = match (lang, action, is_mic) {
        (Language::Fr, Action::Stop, true) => format!("{app} n’utilise plus votre microphone."),
        (Language::Fr, Action::Stop, false) => format!("{app} n’utilise plus votre caméra."),
        (Language::Fr, _, true) => format!("{app} utilise votre microphone."),
        (Language::Fr, _, false) => format!("{app} utilise votre caméra."),

        (Language::De, Action::Stop, true) => format!("{app} verwendet Ihr Mikrofon nicht mehr."),
        (Language::De, Action::Stop, false) => format!("{app} verwendet Ihre Kamera nicht mehr."),
        (Language::De, _, true) => format!("{app} verwendet Ihr Mikrofon."),
        (Language::De, _, false) => format!("{app} verwendet Ihre Kamera."),

        (Language::Es, Action::Stop, true) => format!("{app} ya no usa tu micrófono."),
        (Language::Es, Action::Stop, false) => format!("{app} ya no usa tu cámara."),
        (Language::Es, _, true) => format!("{app} está usando tu micrófono."),
        (Language::Es, _, false) => format!("{app} está usando tu cámara."),

        (Language::Ja, Action::Stop, true) => format!("{app} はマイクの使用を終了しました。"),
        (Language::Ja, Action::Stop, false) => format!("{app} はカメラの使用を終了しました。"),
        (Language::Ja, _, true) => format!("{app} がマイクを使用しています。"),
        (Language::Ja, _, false) => format!("{app} がカメラを使用しています。"),

        (Language::Zh, Action::Stop, true) => format!("{app} 已停止使用您的麦克风。"),
        (Language::Zh, Action::Stop, false) => format!("{app} 已停止使用您的摄像头。"),
        (Language::Zh, _, true) => format!("{app} 正在使用您的麦克风。"),
        (Language::Zh, _, false) => format!("{app} 正在使用您的摄像头。"),

        (Language::Ru, Action::Stop, true) => format!("{app} больше не использует микрофон."),
        (Language::Ru, Action::Stop, false) => format!("{app} больше не использует камеру."),
        (Language::Ru, _, true) => format!("{app} использует ваш микрофон."),
        (Language::Ru, _, false) => format!("{app} использует вашу камеру."),

        (Language::En, Action::Stop, true) => format!("{app} stopped using your microphone."),
        (Language::En, Action::Stop, false) => format!("{app} stopped using your camera."),
        (Language::En, _, true) => format!("{app} is using your microphone."),
        (Language::En, _, false) => format!("{app} is using your camera."),
    };
    (title, body)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::{Activity, Confidence, EnforcementDecision, Resource};

    #[test]
    fn simple_notification_uses_friendly_name_and_hides_technical_metadata() {
        let access = Access {
            key: "test".into(),
            resource: Resource::Camera,
            activity: Activity::Active,
            confidence: Confidence::High,
            enforcement: EnforcementDecision::Alert,
            application: "ktalk.exe".into(),
            pid: Some(1234),
            parent_pid: Some(500),
            parent_name: Some("explorer.exe".into()),
            executable: None,
            signature: None,
            device: None,
            started_at: None,
            modules: vec![],
            evidence: vec![],
            risk: Risk::Unexplained,
            process: None,
        };
        let (title, body) = access_content_with_mode(&access, Action::Start, Language::Fr, false);
        assert_eq!(title, "Caméra en cours d’utilisation");
        assert_eq!(body, "Kontur Talk utilise votre caméra.");
        assert!(!body.contains("PID"));
        assert!(!body.contains("risque"));

        let (_, detailed) = access_content_with_mode(&access, Action::Start, Language::Fr, true);
        assert!(detailed.contains("PID 1234"));
        assert!(detailed.contains("risque"));
    }

    #[test]
    fn simple_notification_never_invents_unattributed_app() {
        let access = Access {
            key: "cam:unattributed".into(),
            resource: Resource::Camera,
            activity: Activity::Active,
            confidence: Confidence::Low,
            enforcement: EnforcementDecision::Alert,
            application: "Unattributed camera stream".into(),
            pid: None,
            parent_pid: None,
            parent_name: None,
            executable: None,
            signature: None,
            device: None,
            started_at: None,
            modules: vec![],
            evidence: vec![],
            risk: Risk::Unexplained,
            process: None,
        };
        let (_, body) = access_content_with_mode(&access, Action::Start, Language::Fr, false);
        assert!(body.contains("non identifiée"));
    }
}
