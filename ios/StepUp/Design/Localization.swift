import Foundation

/// 안드로이드 문자열을 키 그대로 읽는다(Resources/*.lproj — ios/tools/import_strings.py 가 만든다).
/// 서식은 안드로이드와 같은 차례: `L("notification_steps", 1200)` ↔ getString(R.string.notification_steps, 1200).
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), locale: Locale.current, arguments: args)
}
