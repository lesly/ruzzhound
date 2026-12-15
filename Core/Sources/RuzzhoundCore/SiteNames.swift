/// Finds a country by the name of a site, wherever its server is. Catches a .ru site that is hosted in Germany.
public enum SiteNames {
    /// Endings that belong to a country. The ones in another alphabet travel as "xn--".
    private static let endings: [Country: Set<String>] = [
        // The last four are the Cyrillic endings for Russia (rf), rus, children (deti) and Moscow.
        .russia: ["ru", "su", "moscow", "tatar", "xn--p1ai", "xn--p1acf", "xn--d1acj3b", "xn--80adxhks"],
        .belarus: ["by", "xn--90ais"],
        .iran: ["ir", "xn--mgba3a4f16a"],
        .northKorea: ["kp"],
    ]

    /// Well-known services under another ending. None are known for Belarus and North Korea.
    private static let services: [Country: Set<String>] = [
        // Yandex, VK and its ad network, Kaspersky, Dr.Web.
        .russia: [
            "yandex.com", "yandex.net", "yandex.st", "yastatic.net", "yandexcloud.net", "yandexadexchange.net",
            "vk.com", "vk.me", "userapi.com", "vkuser.net", "vkuseraudio.net", "vkuservideo.net", "mycdn.me", "mradx.net",
            "kaspersky.com", "kaspersky-labs.com", "drweb.com",
        ],
        // Aparat, Filimo, Digikala, the messengers Eitaa and Bale, and state television.
        .iran: ["aparat.com", "filimo.com", "digikala.com", "eitaa.com", "bale.ai", "presstv.com"],
    ]

    public static func country(of name: String) -> Country? {
        let parts = name.lowercased().split(separator: ".").map(String.init)
        guard parts.count > 1, let ending = parts.last else { return nil }
        if let match = endings.first(where: { $0.value.contains(ending) }) { return match.key }
        let site = parts.suffix(2).joined(separator: ".")
        return services.first { $0.value.contains(site) }?.key
    }
}
