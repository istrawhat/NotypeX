import AppKit

/// Offline Banglish → বাংলা conversion, used when no API key is set.
///
/// Apple's on-device Bengali model writes romanized Bengali ("amar sonar bangla"). Romanization
/// is ambiguous ("tomar" → তোমার but "kolom" → কলম), so this is an Avro-style phonetic pass plus
/// a dictionary of common words. It's approximate; Claude does the accurate version.
enum BanglishConverter {
    static func convert(_ text: String) -> String {
        // The recognizer writes English speech as normal English: leave English sentences alone.
        if looksEnglish(text) { return text }
        var out = ""
        var word = ""
        func flush() {
            if !word.isEmpty { out += convertWord(word) }
            word = ""
        }
        for ch in text {
            if ch.isASCII && ch.isLetter {
                word.append(ch)
            } else {
                flush()
                out.append(ch == "." ? "।" : ch)
            }
        }
        flush()
        return out
    }

    static func containsBengaliScript(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0980...0x09FF).contains($0.value) }
    }

    private static func convertWord(_ word: String) -> String {
        let lower = word.lowercased()
        if let known = common[lower] { return known }
        // English words inside Bengali speech ("office", "meeting") stay in English. Short words
        // are too ambiguous ("ami", "to"), so only the stoplist decides those.
        if english.contains(lower) || (lower.count >= 4 && isEnglishWord(lower)) { return word }
        return phonetic(Array(lower))
    }

    /// True when most words are English, i.e. the speaker was talking English.
    static func looksEnglish(_ text: String) -> Bool {
        let words = text.lowercased()
            .split(whereSeparator: { !($0.isASCII && $0.isLetter) })
            .map(String.init)
        guard !words.isEmpty else { return false }
        let englishCount = words.filter { common[$0] == nil && (english.contains($0) || isEnglishWord($0)) }.count
        return Double(englishCount) / Double(words.count) >= 0.6
    }

    private static func isEnglishWord(_ word: String) -> Bool {
        let checker = NSSpellChecker.shared
        let range = checker.checkSpelling(of: word, startingAt: 0, language: "en", wrap: false,
                                          inSpellDocumentWithTag: 0, wordCount: nil)
        return range.location == NSNotFound
    }

    /// Consonant pairs that Banglish nearly always means as a যুক্তাক্ষর (conjunct).
    private static let conjunctPairs: Set<String> = [
        "s+t", "s+th", "s+k", "s+p", "s+m", "k+t", "p+t", "m+p", "m+b", "l+p", "b+d", "sh+t", "g+n",
    ]

    /// Consonants that take র-ফলা when followed by r ("prothom" → প্রথম, "gram" → গ্রাম).
    private static let rPhalaBases: Set<String> = [
        "k", "g", "p", "b", "t", "d", "bh", "sh", "s", "ph", "gh", "kh", "th", "dh", "f",
    ]

    // MARK: Phonetic rules

    private static let consonants: [(String, String)] = [
        ("kkh", "ক্ষ"), ("ksh", "ক্ষ"), ("chh", "ছ"), ("kh", "খ"), ("gh", "ঘ"), ("ch", "চ"), ("jh", "ঝ"), ("th", "থ"), ("dh", "ধ"),
        ("ph", "ফ"), ("bh", "ভ"), ("sh", "শ"), ("k", "ক"), ("g", "গ"), ("c", "চ"), ("j", "জ"),
        ("t", "ত"), ("d", "দ"), ("n", "ন"), ("p", "প"), ("f", "ফ"), ("b", "ব"), ("m", "ম"),
        ("r", "র"), ("l", "ল"), ("s", "স"), ("h", "হ"), ("z", "জ"), ("v", "ভ"), ("q", "ক"), ("x", "ক্স"),
    ]

    /// (latin, independent vowel, vowel sign after a consonant)
    private static let vowels: [(String, String, String)] = [
        ("aa", "আ", "া"), ("ee", "ঈ", "ী"), ("oo", "উ", "ু"), ("oi", "ঐ", "ৈ"), ("ou", "ঔ", "ৌ"),
        ("a", "আ", "া"), ("i", "ই", "ি"), ("u", "উ", "ু"), ("e", "এ", "ে"),
    ]

    private static func phonetic(_ chars: [Character]) -> String {
        var out = ""
        var i = 0
        var afterConsonant = false
        var lastConsonant = ""

        func matches(_ s: String) -> Bool {
            let c = Array(s)
            return i + c.count <= chars.count && Array(chars[i..<(i + c.count)]) == c
        }
        func isVowel(_ j: Int) -> Bool { j < chars.count && "aeiou".contains(chars[j]) }

        outer: while i < chars.count {
            let atStart = i == 0

            // "ng": ং before a consonant or at the end ("bangla"), ঙ before a vowel ("ranga").
            if matches("ng") {
                let consonant = isVowel(i + 2)
                out += consonant ? "ঙ" : "ং"
                afterConsonant = consonant
                lastConsonant = consonant ? "ng" : ""
                i += 2
                continue
            }

            for (latin, independent, sign) in vowels where latin.count == 2 && matches(latin) {
                out += afterConsonant ? sign : independent
                afterConsonant = false; lastConsonant = ""; i += 2
                continue outer
            }

            // "o" after a consonant is the inherent vowel mid-word ("kotha" → কথা)
            // and ো at the end ("bhalo" → ভালো).
            if chars[i] == "o" {
                if afterConsonant {
                    if i == chars.count - 1 { out += "ো" }
                } else {
                    out += (atStart && chars.count > 1) ? "অ" : "ও"
                }
                afterConsonant = false; lastConsonant = ""; i += 1
                continue
            }

            for (latin, independent, sign) in vowels where latin.count == 1 && matches(latin) {
                out += afterConsonant ? sign : independent
                afterConsonant = false; lastConsonant = ""; i += 1
                continue outer
            }

            if chars[i] == "y" {
                // য-ফলা after a consonant ("byapar"), য় after a vowel ("kothay").
                out += afterConsonant ? "্য" : (atStart ? "য" : "য়")
                afterConsonant = true; lastConsonant = "y"; i += 1
                continue
            }
            if chars[i] == "w" {
                out += "ও"
                afterConsonant = false; lastConsonant = ""; i += 1
                continue
            }

            for (latin, bengali) in consonants where matches(latin) {
                let rest = Array(chars[(i + latin.count)...])
                if afterConsonant, lastConsonant == "c", latin.hasPrefix("ch") {
                    // "pacchis", "accha": চ + ছ
                    out += "্ছ"
                    afterConsonant = true; lastConsonant = latin; i += latin.count
                    continue outer
                }
                // Conjuncts only where Banglish clearly means one: doubled letters ("shotti"),
                // n + consonant ("kintu", "bondhu"), common clusters ("rasta", "golpo") and র-ফলা.
                // Elsewhere keep the inherent vowel ("korbo", "dekhte"). A final -te/-to/-e suffix
                // after n is not a conjunct ("shunte" → শুনতে).
                let pair = "\(lastConsonant)+\(latin)"
                let suffix = rest == ["e"] || rest == ["o"]
                if afterConsonant,
                   lastConsonant.first == latin.first
                    || (lastConsonant == "n" && !suffix)
                    || conjunctPairs.contains(pair)
                    || (latin == "r" && rPhalaBases.contains(lastConsonant)) {
                    out += "্"
                }
                out += bengali
                afterConsonant = true; lastConsonant = latin; i += latin.count
                continue outer
            }

            out.append(chars[i])
            afterConsonant = false; lastConsonant = ""; i += 1
        }
        return out
    }

    // MARK: Word lists

    private static let common: [String: String] = [
        "tomar": "তোমার", "tomake": "তোমাকে", "tomra": "তোমরা", "tomader": "তোমাদের", "sonar": "সোনার",
        "kothay": "কোথায়", "ache": "আছে", "achhe": "আছে", "acho": "আছো", "achho": "আছো", "achi": "আছি",
        "achhi": "আছি", "kemon": "কেমন", "keno": "কেন", "ki": "কি", "bhalobasi": "ভালোবাসি",
        "valo": "ভালো", "korchi": "করছি", "korcho": "করছো", "korbo": "করব", "korte": "করতে",
        "hoy": "হয়", "hoyeche": "হয়েছে", "hoye": "হয়ে", "chilo": "ছিল", "chhilo": "ছিল",
        "jabo": "যাব", "jai": "যাই", "jao": "যাও", "jodi": "যদি", "je": "যে", "sob": "সব",
        "shob": "সব", "shotti": "সত্যি", "sotti": "সত্যি", "accha": "আচ্ছা", "achha": "আচ্ছা",
        "thik": "ঠিক", "ekta": "একটা", "ekti": "একটি", "duita": "দুইটা", "nai": "নাই", "nei": "নেই",
        "keu": "কেউ", "kichu": "কিছু", "kichhu": "কিছু", "amader": "আমাদের", "dhonnobad": "ধন্যবাদ",
        "bangladesh": "বাংলাদেশ", "to": "তো", "or": "ওর", "ora": "ওরা", "oke": "ওকে", "ota": "ওটা",
        "eta": "এটা", "seta": "সেটা", "kotha": "কথা", "bolchi": "বলছি", "dekho": "দেখো",
        "dekhi": "দেখি", "khub": "খুব", "onek": "অনেক", "bujhis": "বুঝিস", "bujhte": "বুঝতে",
        "parbo": "পারব", "pari": "পারি", "lagbe": "লাগবে", "dorkar": "দরকার", "kal": "কাল",
        "aj": "আজ", "aaj": "আজ", "kaj": "কাজ", "taka": "টাকা", "kintu": "কিন্তু", "bondhu": "বন্ধু",
        "ami": "আমি", "tumi": "তুমি", "apni": "আপনি", "amra": "আমরা", "tui": "তুই", "kire": "কিরে",
        "shunte": "শুনতে", "sunte": "শুনতে", "shunchis": "শুনছিস", "pacchis": "পাচ্ছিস",
        "pachchis": "পাচ্ছিস", "pachis": "পাচ্ছিস", "pariksha": "পরীক্ষা", "porikkha": "পরীক্ষা",
        "porikha": "পরীক্ষা", "parikkha": "পরীক্ষা", "bole": "বলে", "mane": "মানে", "hole": "হলে",
        "pore": "পরে", "kore": "করে", "bose": "বসে", "tobe": "তবে", "sathe": "সাথে", "shathe": "সাথে",
        "songe": "সঙ্গে", "shonge": "সঙ্গে", "ekhane": "এখানে", "okhane": "ওখানে", "bari": "বাড়ি",
        "khabo": "খাব", "gelo": "গেল", "ashbo": "আসব", "ashchi": "আসছি", "ashe": "আসে",
        "guruttopurno": "গুরুত্বপূর্ণ", "gurutvapurna": "গুরুত্বপূর্ণ", "agamikal": "আগামীকাল",
        "agami": "আগামী", "sokal": "সকাল", "shokal": "সকাল", "bikal": "বিকাল", "rat": "রাত",
        "kemne": "কেমনে", "bhalo": "ভালো", "bhai": "ভাই", "apu": "আপু", "dada": "দাদা",
        "shundor": "সুন্দর", "sundor": "সুন্দর", "khoma": "ক্ষমা",
        "shopno": "স্বপ্ন", "swapno": "স্বপ্ন", "rasta": "রাস্তা", "golpo": "গল্প", "achey": "আছে", "acche": "আছে",
    ]

    /// Words that are almost always English in mixed speech — left as typed.
    private static let english: Set<String> = [
        "i", "you", "me", "my", "the", "an", "is", "are", "can", "hear", "hello", "hi", "ok", "okay",
        "yes", "no", "please", "thanks", "thank", "what", "how", "good", "sorry", "meeting", "office",
        "phone", "call", "message", "email", "time", "today", "tomorrow", "sir", "bro", "wow", "nice",
        "cool", "love", "and", "but", "of", "in", "for", "with", "it", "this", "that", "we", "they",
        "she", "not", "will", "just", "app", "file", "send", "check", "done", "test", "google",
    ]
}
