import Foundation

/// The widget's few words in the app's eight languages. A widget cannot read the language chosen inside
/// the app, so it follows the phone. "Today", "Tomorrow", the weekdays and "around %@" are the app's own
/// (`FishForecast/Lang/<code>.json`): change them there and here together (a test compares them).
struct WidgetWords: Sendable, Equatable {
    let code: String
    let today: String
    let tomorrow: String
    /// Monday first.
    let weekdays: [String]
    /// "around %@", with the hour for `%@`.
    let around: String
    let quiet: String
    /// Said with the app's name while there is no forecast to show yet.
    let waiting: String

    func around(_ time: String) -> String { around.replacingOccurrences(of: "%@", with: time) }

    /// "Tomorrow" for the day after today, else the weekday's short name.
    func name(of day: TodayDay, after today: TodayDay) -> String {
        guard let a = today.weekday, let b = day.weekday else { return day.d }
        return (a + 1) % 7 == b ? tomorrow : weekdays[b]
    }

    /// The first of the phone's languages the app has (as `Lang.phone` in the app).
    static var phone: WidgetWords { of(Locale.preferredLanguages) }

    static func of(_ preferred: [String]) -> WidgetWords {
        for language in preferred {
            if let words = all[String(language.prefix(2)).lowercased()] { return words }
        }
        return all["en"]!
    }

    static let all: [String: WidgetWords] = [
        "en": WidgetWords(
            code: "en", today: "Today", tomorrow: "Tomorrow",
            weekdays: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"],
            around: "around %@", quiet: "A quiet day",
            waiting: "The forecast is on its way."),
        "tr": WidgetWords(
            code: "tr", today: "Bugün", tomorrow: "Yarın",
            weekdays: ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"],
            around: "%@ civarı", quiet: "Sakin bir gün",
            waiting: "Tahmin yolda."),
        "nl": WidgetWords(
            code: "nl", today: "Vandaag", tomorrow: "Morgen",
            weekdays: ["Ma", "Di", "Wo", "Do", "Vr", "Za", "Zo"],
            around: "rond %@", quiet: "Een rustige dag",
            waiting: "De verwachting is onderweg."),
        "de": WidgetWords(
            code: "de", today: "Heute", tomorrow: "Morgen",
            weekdays: ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"],
            around: "Gegen %@", quiet: "Ein ruhiger Tag",
            waiting: "Die Vorhersage ist unterwegs."),
        "fr": WidgetWords(
            code: "fr", today: "Aujourd’hui", tomorrow: "Demain",
            weekdays: ["Lun", "Mar", "Mer", "Jeu", "Ven", "Sam", "Dim"],
            around: "vers %@", quiet: "Journée calme",
            waiting: "Les prévisions arrivent."),
        "es": WidgetWords(
            code: "es", today: "Hoy", tomorrow: "Mañana",
            weekdays: ["Lun", "Mar", "Mié", "Jue", "Vie", "Sáb", "Dom"],
            around: "hacia las %@", quiet: "Día tranquilo",
            waiting: "El pronóstico está en camino."),
        "pt": WidgetWords(
            code: "pt", today: "Hoje", tomorrow: "Amanhã",
            weekdays: ["Seg", "Ter", "Qua", "Qui", "Sex", "Sáb", "Dom"],
            around: "por volta das %@", quiet: "Dia calmo",
            waiting: "A previsão vem a caminho."),
        "ar": WidgetWords(
            code: "ar", today: "اليوم", tomorrow: "غداً",
            weekdays: ["اثن", "ثلا", "أرب", "خمي", "جمع", "سبت", "أحد"],
            around: "حوالي %@", quiet: "يوم هادئ",
            waiting: "التوقعات في الطريق."),
    ]
}
