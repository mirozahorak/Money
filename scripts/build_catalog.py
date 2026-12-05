#!/usr/bin/env python3
"""
Builds MoneyKit's curated currency catalog.

Why this exists: the upstream source lists ~340 entries that mix fiat with crypto and
metals, and lists deprecated codes right beside the codes that replaced them (ZWL next
to ZWG, SLL next to SLE). Shipping it raw would offer users currencies that no longer
exist and format most of them with the wrong number of decimals.

So the ISO 4217 metadata below is authored, then cross-referenced against what upstream
actually prices. Output: Sources/MoneyKit/Catalog/Resources/currencies.json

Usage:  ./scripts/build_catalog.py [--check]
        --check  verify the committed catalog matches upstream (for CI); non-zero on drift
"""

import json
import sys
import urllib.request
from pathlib import Path

UPSTREAM = "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies.json"
OUT = Path(__file__).resolve().parent.parent / "MoneyKit/Sources/MoneyKit/Catalog/Resources/currencies.json"

AF, AS, EU, NA, SA, OC, GL = "Africa", "Asia", "Europe", "North America", "South America", "Oceania", "Global"

# ISO 4217 minor units that are NOT 2. Getting these wrong shows "UGX 3,664.44"
# for a currency that has no subunit at all.
DECIMALS = {
    **{c: 0 for c in ["BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG",
                      "RWF", "UGX", "UYI", "VND", "VUV", "XAF", "XOF", "XPF", "IQD_NONE"]},
    **{c: 3 for c in ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]},
    **{c: 4 for c in ["CLF", "UYW"]},
}

# Codes withdrawn or redenominated. Hidden by default; kept so old data still resolves.
DEPRECATED = {
    "ZWL": ("ZWG", "Replaced by the Zimbabwe Gold (ZWG) in 2024"),
    "SLL": ("SLE", "Redenominated 1000:1 to SLE in 2022"),
    "VEF": ("VES", "Redenominated to VES in 2018"),
    "MRO": ("MRU", "Redenominated 10:1 to MRU in 2018"),
    "STD": ("STN", "Redenominated 1000:1 to STN in 2018"),
    "BYR": ("BYN", "Redenominated 10000:1 to BYN in 2016"),
    "HRK": ("EUR", "Croatia adopted the euro in 2023"),
    "LTL": ("EUR", "Lithuania adopted the euro in 2015"),
    "LVL": ("EUR", "Latvia adopted the euro in 2014"),
    "EEK": ("EUR", "Estonia adopted the euro in 2011"),
    "SKK": ("EUR", "Slovakia adopted the euro in 2009"),
    "SIT": ("EUR", "Slovenia adopted the euro in 2007"),
    "CYP": ("EUR", "Cyprus adopted the euro in 2008"),
    "MTL": ("EUR", "Malta adopted the euro in 2008"),
    "ROL": ("RON", "Redenominated to RON in 2005"),
    "TRL": ("TRY", "Redenominated to TRY in 2005"),
    "MZM": ("MZN", "Redenominated to MZN in 2006"),
    "GHC": ("GHS", "Redenominated to GHS in 2007"),
    "SDD": ("SDG", "Replaced by SDG in 2007"),
    "AFA": ("AFN", "Replaced by AFN in 2003"),
    "AZM": ("AZN", "Redenominated to AZN in 2006"),
    "SRG": ("SRD", "Replaced by SRD in 2004"),
    "TMM": ("TMT", "Redenominated to TMT in 2009"),
    "VEB": ("VEF", "Redenominated to VEF in 2008"),
    "ZMK": ("ZMW", "Redenominated to ZMW in 2013"),
    "UYP": ("UYU", "Historical Uruguayan peso"),
    "ARL": ("ARS", "Historical Argentine peso"),
    "BYB": ("BYN", "Historical Belarusian ruble"),
    "PLZ": ("PLN", "Redenominated to PLN in 1995"),
    "UAK": ("UAH", "Replaced by UAH in 1996"),
    "RUR": ("RUB", "Redenominated to RUB in 1998"),
    "BGL": ("BGN", "Redenominated to BGN in 1999"),
    "ESP": ("EUR", "Replaced by the euro"),
    "FRF": ("EUR", "Replaced by the euro"),
    "DEM": ("EUR", "Replaced by the euro"),
    "ITL": ("EUR", "Replaced by the euro"),
    "NLG": ("EUR", "Replaced by the euro"),
    "BEF": ("EUR", "Replaced by the euro"),
    "ATS": ("EUR", "Replaced by the euro"),
    "PTE": ("EUR", "Replaced by the euro"),
    "IEP": ("EUR", "Replaced by the euro"),
    "FIM": ("EUR", "Replaced by the euro"),
    "GRD": ("EUR", "Replaced by the euro"),
    "LUF": ("EUR", "Replaced by the euro"),
    "XEU": ("EUR", "Replaced by the euro in 1999"),
}

# Circulating, but the quoted rate is often not obtainable — official pegs and parallel
# markets can differ by multiples. Users deciding about real money deserve the warning.
RESTRICTED = {
    "IRR": "Multiple official rates; the parallel market rate differs substantially",
    "SYP": "Official and parallel market rates diverge substantially",
    "VES": "High inflation; rate moves rapidly and may be stale",
    "ZWG": "Recently introduced; parallel market rates differ substantially",
    "LBP": "Official and parallel market rates diverge substantially",
    "KPW": "Not traded openly; quoted rate is nominal",
    "CUP": "Multiple official exchange rates in use",
    "SSP": "Parallel market rate differs substantially from the official rate",
    "SDG": "Conflict-affected; rates unreliable and often stale",
    "MMK": "Official rate is managed; parallel market differs",
    "ARS": "Capital controls; multiple parallel rates in common use",
    "AFN": "Restricted financial system; rates may be unreliable",
    "YER": "Conflict-affected; competing rates in different regions",
    "LYD": "Parallel market rate differs from the official rate",
    "ETB": "Recently liberalised; rates moving rapidly",
    "NGN": "Recent devaluation; parallel market rates may differ",
    "NIO": "Managed crawling peg",
    "TMT": "Official peg differs substantially from the parallel market",
    "ERN": "Fixed official peg; limited convertibility",
    "ZWL": "Superseded currency; historical data only",
}

# code: (name, country, continent, symbol)
FIAT = {
    # ---- Africa
    "AOA": ("Angolan Kwanza", "Angola", AF, "Kz"),
    "BIF": ("Burundian Franc", "Burundi", AF, "FBu"),
    "BWP": ("Botswanan Pula", "Botswana", AF, "P"),
    "CDF": ("Congolese Franc", "DR Congo", AF, "FC"),
    "CVE": ("Cape Verdean Escudo", "Cape Verde", AF, "$"),
    "DJF": ("Djiboutian Franc", "Djibouti", AF, "Fdj"),
    "DZD": ("Algerian Dinar", "Algeria", AF, "د.ج"),
    "EGP": ("Egyptian Pound", "Egypt", AF, "E£"),
    "ERN": ("Eritrean Nakfa", "Eritrea", AF, "Nfk"),
    "ETB": ("Ethiopian Birr", "Ethiopia", AF, "Br"),
    "GHS": ("Ghanaian Cedi", "Ghana", AF, "₵"),
    "GMD": ("Gambian Dalasi", "Gambia", AF, "D"),
    "GNF": ("Guinean Franc", "Guinea", AF, "FG"),
    "KES": ("Kenyan Shilling", "Kenya", AF, "KSh"),
    "KMF": ("Comorian Franc", "Comoros", AF, "CF"),
    "LRD": ("Liberian Dollar", "Liberia", AF, "L$"),
    "LSL": ("Lesotho Loti", "Lesotho", AF, "L"),
    "LYD": ("Libyan Dinar", "Libya", AF, "ل.د"),
    "MAD": ("Moroccan Dirham", "Morocco", AF, "د.م."),
    "MGA": ("Malagasy Ariary", "Madagascar", AF, "Ar"),
    "MRU": ("Mauritanian Ouguiya", "Mauritania", AF, "UM"),
    "MUR": ("Mauritian Rupee", "Mauritius", AF, "₨"),
    "MWK": ("Malawian Kwacha", "Malawi", AF, "MK"),
    "MZN": ("Mozambican Metical", "Mozambique", AF, "MT"),
    "NAD": ("Namibian Dollar", "Namibia", AF, "N$"),
    "NGN": ("Nigerian Naira", "Nigeria", AF, "₦"),
    "RWF": ("Rwandan Franc", "Rwanda", AF, "FRw"),
    "SCR": ("Seychellois Rupee", "Seychelles", AF, "₨"),
    "SDG": ("Sudanese Pound", "Sudan", AF, "ج.س."),
    "SHP": ("Saint Helena Pound", "Saint Helena", AF, "£"),
    "SLE": ("Sierra Leonean Leone", "Sierra Leone", AF, "Le"),
    "SOS": ("Somali Shilling", "Somalia", AF, "Sh"),
    "SSP": ("South Sudanese Pound", "South Sudan", AF, "£"),
    "STN": ("São Tomé & Príncipe Dobra", "São Tomé and Príncipe", AF, "Db"),
    "SZL": ("Swazi Lilangeni", "Eswatini", AF, "L"),
    "TND": ("Tunisian Dinar", "Tunisia", AF, "د.ت"),
    "TZS": ("Tanzanian Shilling", "Tanzania", AF, "TSh"),
    "UGX": ("Ugandan Shilling", "Uganda", AF, "USh"),
    "XAF": ("Central African CFA Franc", "Central Africa", AF, "FCFA"),
    "XOF": ("West African CFA Franc", "West Africa", AF, "CFA"),
    "ZAR": ("South African Rand", "South Africa", AF, "R"),
    "ZMW": ("Zambian Kwacha", "Zambia", AF, "ZK"),
    "ZWG": ("Zimbabwe Gold", "Zimbabwe", AF, "ZiG"),
    # ---- Asia
    "AED": ("UAE Dirham", "United Arab Emirates", AS, "د.إ"),
    "AFN": ("Afghan Afghani", "Afghanistan", AS, "؋"),
    "AMD": ("Armenian Dram", "Armenia", AS, "֏"),
    "AZN": ("Azerbaijani Manat", "Azerbaijan", AS, "₼"),
    "BDT": ("Bangladeshi Taka", "Bangladesh", AS, "৳"),
    "BHD": ("Bahraini Dinar", "Bahrain", AS, ".د.ب"),
    "BND": ("Brunei Dollar", "Brunei", AS, "B$"),
    "BTN": ("Bhutanese Ngultrum", "Bhutan", AS, "Nu."),
    "CNY": ("Chinese Yuan", "China", AS, "¥"),
    "GEL": ("Georgian Lari", "Georgia", AS, "₾"),
    "HKD": ("Hong Kong Dollar", "Hong Kong", AS, "HK$"),
    "IDR": ("Indonesian Rupiah", "Indonesia", AS, "Rp"),
    "ILS": ("Israeli New Shekel", "Israel", AS, "₪"),
    "INR": ("Indian Rupee", "India", AS, "₹"),
    "IQD": ("Iraqi Dinar", "Iraq", AS, "ع.د"),
    "IRR": ("Iranian Rial", "Iran", AS, "﷼"),
    "JOD": ("Jordanian Dinar", "Jordan", AS, "د.ا"),
    "JPY": ("Japanese Yen", "Japan", AS, "¥"),
    "KGS": ("Kyrgystani Som", "Kyrgyzstan", AS, "с"),
    "KHR": ("Cambodian Riel", "Cambodia", AS, "៛"),
    "KPW": ("North Korean Won", "North Korea", AS, "₩"),
    "KRW": ("South Korean Won", "South Korea", AS, "₩"),
    "KWD": ("Kuwaiti Dinar", "Kuwait", AS, "د.ك"),
    "KZT": ("Kazakhstani Tenge", "Kazakhstan", AS, "₸"),
    "LAK": ("Laotian Kip", "Laos", AS, "₭"),
    "LBP": ("Lebanese Pound", "Lebanon", AS, "ل.ل"),
    "LKR": ("Sri Lankan Rupee", "Sri Lanka", AS, "₨"),
    "MMK": ("Myanmar Kyat", "Myanmar", AS, "K"),
    "MNT": ("Mongolian Tugrik", "Mongolia", AS, "₮"),
    "MOP": ("Macanese Pataca", "Macau", AS, "MOP$"),
    "MVR": ("Maldivian Rufiyaa", "Maldives", AS, "Rf"),
    "MYR": ("Malaysian Ringgit", "Malaysia", AS, "RM"),
    "NPR": ("Nepalese Rupee", "Nepal", AS, "₨"),
    "OMR": ("Omani Rial", "Oman", AS, "ر.ع."),
    "PHP": ("Philippine Peso", "Philippines", AS, "₱"),
    "PKR": ("Pakistani Rupee", "Pakistan", AS, "₨"),
    "QAR": ("Qatari Riyal", "Qatar", AS, "ر.ق"),
    "SAR": ("Saudi Riyal", "Saudi Arabia", AS, "ر.س"),
    "SGD": ("Singapore Dollar", "Singapore", AS, "S$"),
    "SYP": ("Syrian Pound", "Syria", AS, "£S"),
    "THB": ("Thai Baht", "Thailand", AS, "฿"),
    "TJS": ("Tajikistani Somoni", "Tajikistan", AS, "ЅМ"),
    "TMT": ("Turkmenistani Manat", "Turkmenistan", AS, "m"),
    "TRY": ("Turkish Lira", "Türkiye", AS, "₺"),
    "TWD": ("New Taiwan Dollar", "Taiwan", AS, "NT$"),
    "UZS": ("Uzbekistani Som", "Uzbekistan", AS, "so'm"),
    "VND": ("Vietnamese Dong", "Vietnam", AS, "₫"),
    "YER": ("Yemeni Rial", "Yemen", AS, "﷼"),
    # ---- Europe
    "ALL": ("Albanian Lek", "Albania", EU, "L"),
    "BAM": ("Bosnia-Herzegovina Mark", "Bosnia and Herzegovina", EU, "KM"),
    "BGN": ("Bulgarian Lev", "Bulgaria", EU, "лв"),
    "BYN": ("Belarusian Ruble", "Belarus", EU, "Br"),
    "CHF": ("Swiss Franc", "Switzerland", EU, "CHF"),
    "CZK": ("Czech Koruna", "Czechia", EU, "Kč"),
    "DKK": ("Danish Krone", "Denmark", EU, "kr"),
    "EUR": ("Euro", "Eurozone", EU, "€"),
    "FOK": ("Faroese Króna", "Faroe Islands", EU, "kr"),
    "GBP": ("British Pound", "United Kingdom", EU, "£"),
    "GGP": ("Guernsey Pound", "Guernsey", EU, "£"),
    "GIP": ("Gibraltar Pound", "Gibraltar", EU, "£"),
    "HUF": ("Hungarian Forint", "Hungary", EU, "Ft"),
    "IMP": ("Isle of Man Pound", "Isle of Man", EU, "£"),
    "ISK": ("Icelandic Króna", "Iceland", EU, "kr"),
    "JEP": ("Jersey Pound", "Jersey", EU, "£"),
    "MDL": ("Moldovan Leu", "Moldova", EU, "L"),
    "MKD": ("Macedonian Denar", "North Macedonia", EU, "ден"),
    "NOK": ("Norwegian Krone", "Norway", EU, "kr"),
    "PLN": ("Polish Złoty", "Poland", EU, "zł"),
    "RON": ("Romanian Leu", "Romania", EU, "lei"),
    "RSD": ("Serbian Dinar", "Serbia", EU, "дин."),
    "RUB": ("Russian Ruble", "Russia", EU, "₽"),
    "SEK": ("Swedish Krona", "Sweden", EU, "kr"),
    "UAH": ("Ukrainian Hryvnia", "Ukraine", EU, "₴"),
    # ---- North America
    "AWG": ("Aruban Florin", "Aruba", NA, "ƒ"),
    "BBD": ("Barbadian Dollar", "Barbados", NA, "Bds$"),
    "BMD": ("Bermudan Dollar", "Bermuda", NA, "$"),
    "BSD": ("Bahamian Dollar", "Bahamas", NA, "B$"),
    "BZD": ("Belize Dollar", "Belize", NA, "BZ$"),
    "CAD": ("Canadian Dollar", "Canada", NA, "C$"),
    "CRC": ("Costa Rican Colón", "Costa Rica", NA, "₡"),
    "CUP": ("Cuban Peso", "Cuba", NA, "₱"),
    "DOP": ("Dominican Peso", "Dominican Republic", NA, "RD$"),
    "GTQ": ("Guatemalan Quetzal", "Guatemala", NA, "Q"),
    "HNL": ("Honduran Lempira", "Honduras", NA, "L"),
    "HTG": ("Haitian Gourde", "Haiti", NA, "G"),
    "JMD": ("Jamaican Dollar", "Jamaica", NA, "J$"),
    "KYD": ("Cayman Islands Dollar", "Cayman Islands", NA, "CI$"),
    "MXN": ("Mexican Peso", "Mexico", NA, "MX$"),
    "NIO": ("Nicaraguan Córdoba", "Nicaragua", NA, "C$"),
    "PAB": ("Panamanian Balboa", "Panama", NA, "B/."),
    "TTD": ("Trinidad & Tobago Dollar", "Trinidad and Tobago", NA, "TT$"),
    "USD": ("US Dollar", "United States", NA, "$"),
    "XCD": ("East Caribbean Dollar", "Eastern Caribbean", NA, "EC$"),
    # ---- South America
    "ARS": ("Argentine Peso", "Argentina", SA, "AR$"),
    "BOB": ("Bolivian Boliviano", "Bolivia", SA, "Bs."),
    "BRL": ("Brazilian Real", "Brazil", SA, "R$"),
    "CLP": ("Chilean Peso", "Chile", SA, "CLP$"),
    "COP": ("Colombian Peso", "Colombia", SA, "COL$"),
    "FKP": ("Falkland Islands Pound", "Falkland Islands", SA, "£"),
    "GYD": ("Guyanaese Dollar", "Guyana", SA, "G$"),
    "PEN": ("Peruvian Sol", "Peru", SA, "S/."),
    "PYG": ("Paraguayan Guarani", "Paraguay", SA, "₲"),
    "SRD": ("Surinamese Dollar", "Suriname", SA, "$"),
    "UYU": ("Uruguayan Peso", "Uruguay", SA, "$U"),
    "VES": ("Venezuelan Bolívar", "Venezuela", SA, "Bs."),
    # ---- Oceania
    "AUD": ("Australian Dollar", "Australia", OC, "A$"),
    "FJD": ("Fijian Dollar", "Fiji", OC, "FJ$"),
    "KID": ("Kiribati Dollar", "Kiribati", OC, "$"),
    "NZD": ("New Zealand Dollar", "New Zealand", OC, "NZ$"),
    "PGK": ("Papua New Guinean Kina", "Papua New Guinea", OC, "K"),
    "SBD": ("Solomon Islands Dollar", "Solomon Islands", OC, "SI$"),
    "TOP": ("Tongan Paʻanga", "Tonga", OC, "T$"),
    "TVD": ("Tuvaluan Dollar", "Tuvalu", OC, "$"),
    "VUV": ("Vanuatu Vatu", "Vanuatu", OC, "VT"),
    "WST": ("Samoan Tala", "Samoa", OC, "WS$"),
    "XPF": ("CFP Franc", "French Polynesia", OC, "₣"),
    # ---- Global
    "XDR": ("IMF Special Drawing Rights", "International Monetary Fund", GL, "SDR"),
}

METALS = {
    "XAU": ("Gold (troy ounce)", "Precious metal", GL, "Au"),
    "XAG": ("Silver (troy ounce)", "Precious metal", GL, "Ag"),
    "XPT": ("Platinum (troy ounce)", "Precious metal", GL, "Pt"),
    "XPD": ("Palladium (troy ounce)", "Precious metal", GL, "Pd"),
}


def fetch_upstream():
    with urllib.request.urlopen(UPSTREAM, timeout=30) as r:
        return json.load(r)


def build(upstream):
    available = {c.upper() for c in upstream}
    entries, missing = [], []

    def add(code, name, country, continent, symbol, kind, status, replaced_by=None, caveat=None):
        entries.append({
            "code": code, "name": name, "country": country, "continent": continent,
            "symbol": symbol, "decimals": DECIMALS.get(code, 2), "kind": kind,
            "status": status,
            **({"replacedBy": replaced_by} if replaced_by else {}),
            **({"caveat": caveat} if caveat else {}),
        })

    for code, (name, country, continent, symbol) in sorted(FIAT.items()):
        # Deliberately kept even when upstream has stopped pricing them. These are real
        # currencies, and upstream's set demonstrably shrinks without notice (341 -> 338
        # entries over five weeks in mid-2026, silently dropping SYP and KPW). Keeping
        # the entry lets the app say "not currently priced" instead of having the
        # currency vanish, and preserves any history already collected.
        if code not in available:
            missing.append(code)
        status = "restricted" if code in RESTRICTED else "active"
        add(code, name, country, continent, symbol, "fiat", status, None, RESTRICTED.get(code))

    for code, (name, country, continent, symbol) in sorted(METALS.items()):
        if code in available:
            add(code, name, country, continent, symbol, "metal", "active")

    for code, (replacement, why) in sorted(DEPRECATED.items()):
        if code in available:
            name, country, continent, symbol = FIAT.get(
                code, (f"{code} (withdrawn)", "Withdrawn", GL, None))
            add(code, name, country, continent, symbol, "fiat", "deprecated", replacement, why)

    return entries, missing, available


def main():
    check = "--check" in sys.argv
    upstream = fetch_upstream()
    entries, missing, available = build(upstream)

    curated = {e["code"] for e in entries}
    uncurated = sorted(available - curated)

    payload = {
        "version": 1,
        "source": UPSTREAM,
        # Curated currencies upstream was not pricing when this catalog was built.
        # Informational: absence is ultimately a runtime fact, but recording it here
        # makes upstream's shrinking coverage visible in review rather than silent.
        "notPricedAtBuild": sorted(missing),
        "currencies": entries,
    }
    text = json.dumps(payload, ensure_ascii=False, indent=2) + "\n"

    print(f"upstream entries : {len(available)}")
    print(f"curated          : {len(entries)}  "
          f"(fiat {sum(1 for e in entries if e['kind'] == 'fiat' and e['status'] != 'deprecated')}, "
          f"metals {sum(1 for e in entries if e['kind'] == 'metal')}, "
          f"deprecated {sum(1 for e in entries if e['status'] == 'deprecated')}, "
          f"restricted {sum(1 for e in entries if e['status'] == 'restricted')})")
    if missing:
        print(f"NOTE: kept in catalog but not priced upstream right now: {missing}")
    print(f"uncurated upstream codes (crypto/indices, ignored): {len(uncurated)}")

    if check:
        if not OUT.exists():
            print("FAIL: catalog missing"); return 1
        if OUT.read_text() != text:
            print("DRIFT: committed catalog differs from freshly built one"); return 1
        print("PASS: catalog matches upstream")
        return 0

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(text)
    print(f"wrote {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
