#!/usr/bin/env python3
"""
UyduBul Pro — 33 Uydu Tüm Kanallar & Logolar Veritabanı Üreticisi.
1) GitHub ciefp/ciefpsettings-enigma2 (75E-34W motor listesi) lamedb dosyasından
   Türkiye'den alınabilen 33 uydudaki TÜM güncel TV kanallarını (frekans, pol, SR, FEC, DVB-S/S2, kalite) çeker.
2) iptv-org açık kaynak API'sinden (67.000+ PNG/JPG logo) her kanalın gerçek logosunu eşleştirir.
3) assets/data/channels_all.json dosyasını üretir.
"""

import json
import os
import re
import urllib.request

OUT_PATH = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "assets", "data", "channels_all.json"
)

HEADERS = {"User-Agent": "UyduBulPro-ChannelIndexer/1.0"}

# Enigma2 lamedb orbital position (tenths of degree; west is negative OR 3600+deg) -> (sat_id, short_name)
SAT_MAP = {
    420:  ("turksat_42e", "Türksat 42°E"),
    130:  ("hotbird_13e", "Hotbird 13°E"),
    70:   ("eutelsat_7e", "Eutelsat 7°E"),
    192:  ("astra_19e", "Astra 19.2°E"),
    460:  ("azerspace_46e", "Azerspace 46°E"),
    310:  ("turksat_31e", "Türksat 31°E"),
    390:  ("hellassat_39e", "Hellas Sat 39°E"),
    -300: ("hispasat_30w", "Hispasat 30°W"),
    -150: ("telstar_15w", "Telstar 15°W"),
    -80:  ("eutelsat_8w", "Eutelsat 8°W"),
    -70:  ("nilesat_7w", "Nilesat 7°W"),
    -50:  ("eutelsat_5w", "Eutelsat 5°W"),
    -40:  ("amos_4w", "Amos 4°W"),
    -8:   ("thor_08w", "Thor 0.8°W"),
    19:   ("bulgariasat_19e", "BulgariaSat 1.9°E"),
    48:   ("astra_48e", "Astra 4.8°E"),
    49:   ("astra_48e", "Astra 4.8°E"),
    90:   ("eutelsat_9e", "Eutelsat 9°E"),
    100:  ("eutelsat_10e", "Eutelsat 10°E"),
    160:  ("eutelsat_16e", "Eutelsat 16°E"),
    216:  ("eutelsat_21e", "Eutelsat 21.6°E"),
    235:  ("astra_235e", "Astra 23.5°E"),
    260:  ("badr_26e", "Badr 26°E"),
    282:  ("astra_282e", "Astra 28.2°E"),
    305:  ("arabsat_305e", "Arabsat 30.5°E"),
    330:  ("eutelsat_33e", "Eutelsat 33°E"),
    360:  ("eutelsat_36e", "Eutelsat 36°E"),
    520:  ("turkmenalem_52e", "TürkmenÄlem 52°E"),
    525:  ("yahsat_525e", "Yahsat 52.5°E"),
    530:  ("express_53e", "Express 53°E"),
    570:  ("nss12_57e", "NSS-12 57°E"),
    620:  ("intelsat_62e", "Intelsat 62°E"),
    750:  ("abs2_75e", "ABS-2 75°E"),
    800:  ("express_80e", "Express 80°E"),
}

FEC_MAP = {
    0: "Auto", 1: "1/2", 2: "2/3", 3: "3/4", 4: "5/6", 5: "7/8",
    6: "8/9", 7: "3/5", 8: "4/5", 9: "9/10", 10: "6/7", 15: "Auto",
}
POL_MAP = {0: "H", 1: "V", 2: "L", 3: "R"}


def fetch_text(url: str, timeout: int = 35) -> str:
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read().decode("utf-8", errors="ignore")


def normalize_name(name: str) -> str:
    s = name.lower()
    s = re.sub(r"\b(hd|sd|uhd|4k|fhd|tv|turkiye|turkey|tr|int|international|europe|avrupa|plus)\b", "", s)
    s = re.sub(r"[^a-z0-9]", "", s)
    return s


def load_iptv_org_logos() -> dict:
    print("Logo veritabani indiriliyor (iptv-org)...")
    logo_by_id = {}
    logos_raw = json.loads(fetch_text("https://iptv-org.github.io/api/logos.json", timeout=40))
    for item in logos_raw:
        url = item.get("url") or ""
        fmt = (item.get("format") or "").lower()
        if not url.startswith("http"):
            continue
        if fmt in ("svg", "webp") or url.lower().endswith(".svg"):
            continue
        cid = item.get("channel")
        if cid and cid not in logo_by_id:
            logo_by_id[cid] = url

    name_to_logo = {}
    channels_raw = json.loads(fetch_text("https://iptv-org.github.io/api/channels.json", timeout=40))
    for ch in channels_raw:
        cid = ch.get("id")
        logo = logo_by_id.get(cid)
        if not logo:
            continue
        country = (ch.get("country") or "").upper()
        names = [ch.get("name") or ""] + (ch.get("alt_names") or [])
        for nm in names:
            if not nm:
                continue
            exact = nm.strip().lower()
            norm = normalize_name(nm)
            if exact and (exact not in name_to_logo or country == "TR"):
                name_to_logo[exact] = logo
            if norm and len(norm) >= 2 and (norm not in name_to_logo or country == "TR"):
                name_to_logo[norm] = logo

    print(f"Toplam {len(name_to_logo)} logo anahtari hazir.")
    return name_to_logo


def find_lamedb_url() -> str:
    print("ciefpsettings-enigma2 deposundan en guncel 75E-34W motor listesi araniyor...")
    contents = json.loads(fetch_text("https://api.github.com/repos/ciefp/ciefpsettings-enigma2/contents"))
    best_dir = None
    for item in contents:
        if item.get("type") == "dir":
            nm = item.get("name", "")
            if "75E" in nm and "34W" in nm:
                best_dir = nm
                break
            if "motor" in nm.lower() or "42E" in nm:
                best_dir = nm
    if not best_dir:
        raise RuntimeError("Uygun motor klasoru bulunamadi!")
    print(f"Secilen klasor: {best_dir}")
    return f"https://raw.githubusercontent.com/ciefp/ciefpsettings-enigma2/master/{best_dir}/lamedb"


def resolve_sat(orb_pos: int):
    # Enigma2 bazen batı boylamını 3600 - X (örn 3530 = -70) veya negatif (-70) verir
    if orb_pos > 1800:
        orb_pos = orb_pos - 3600
    # 1-2 onda-derece toleransla en yakın uyduyu bul (örn 420 -> 420, 72 -> 70, 192 -> 192)
    if orb_pos in SAT_MAP:
        return SAT_MAP[orb_pos]
    for delta in (-2, -1, 1, 2):
        if (orb_pos + delta) in SAT_MAP:
            return SAT_MAP[orb_pos + delta]
    return None


def parse_lamedb(lamedb_text: str, logo_map: dict) -> list:
    lines = lamedb_text.splitlines()
    transponders = {}
    channels = []
    seen = set()

    i = 0
    n = len(lines)
    mode = None

    while i < n:
        line = lines[i].strip()
        if line == "transponders":
            mode = "tp"
            i += 1
            continue
        if line == "services":
            mode = "srv"
            i += 1
            continue
        if line == "end":
            mode = None
            i += 1
            continue

        if mode == "tp":
            # Format:
            # namespace:tsid:onid
            # \ts freq_khz:sr_hz:pol:fec:orb_pos:inversion:flags:system:modulation:...
            # /
            if i + 2 < n and lines[i + 2].strip() == "/":
                tp_key = lines[i].strip().lower()
                tp_data = lines[i + 1].strip()
                if tp_data.startswith("s "):
                    parts = tp_data[2:].split(":")
                    if len(parts) >= 5:
                        try:
                            freq_mhz = round(int(parts[0]) / 1000.0)
                            sr = round(int(parts[1]) / 1000.0)
                            pol = POL_MAP.get(int(parts[2]), "H")
                            fec = FEC_MAP.get(int(parts[3]), "3/4")
                            orb_pos = int(parts[4])
                            sys_val = int(parts[7]) if len(parts) > 7 and parts[7].isdigit() else 0
                            mod = "DVB-S2" if sys_val == 1 else "DVB-S"
                            sat_info = resolve_sat(orb_pos)
                            if sat_info and 3000 <= freq_mhz <= 13000 and sr >= 1000:
                                transponders[tp_key] = {
                                    "sat_id": sat_info[0],
                                    "sat_name": sat_info[1],
                                    "freq": freq_mhz,
                                    "pol": pol,
                                    "sr": sr,
                                    "fec": fec,
                                    "mod": mod,
                                }
                        except ValueError:
                            pass
                i += 3
                continue

        if mode == "srv":
            # Format:
            # sid:namespace:tsid:onid:stype:number
            # Channel Name
            # p:Provider,c:...
            if i + 2 < n:
                hdr = lines[i].strip().split(":")
                ch_name = lines[i + 1].strip()
                meta = lines[i + 2].strip()
                if len(hdr) >= 5 and ch_name:
                    tp_key = f"{hdr[1]}:{hdr[2]}:{hdr[3]}".lower()
                    tp = transponders.get(tp_key)
                    if tp:
                        try:
                            stype = int(hdr[4])
                        except ValueError:
                            stype = 0
                        # Sadece TV kanalları: 1=SD TV, 22=AVC SD/HD, 25=HD TV, 31=4K UHD TV
                        if stype in (1, 17, 22, 25, 31):
                            # Provider / kategori
                            m_prov = re.search(r"p:([^,]+)", meta)
                            provider = m_prov.group(1).strip() if m_prov else "Genel"
                            if not provider:
                                provider = "Genel"

                            # Kalite
                            upper = ch_name.upper()
                            if stype == 31 or "4K" in upper or "UHD" in upper:
                                quality = "4K"
                            elif stype == 25 or "HD" in upper:
                                quality = "HD"
                            else:
                                quality = "SD"

                            # Şifre kontrolü: lamedb'de C:xxxx CAID yoksa genelde şifresizdir (bazı kanallarda f: flags olur)
                            is_fta = ("C:" not in meta)

                            exact_k = ch_name.lower()
                            norm_k = normalize_name(ch_name)
                            logo = logo_map.get(exact_k) or logo_map.get(norm_k) or ""

                            dedup = (tp["sat_id"], exact_k, tp["freq"], tp["pol"])
                            if dedup not in seen:
                                seen.add(dedup)
                                channels.append({
                                    "s": tp["sat_id"],
                                    "sn": tp["sat_name"],
                                    "n": ch_name,
                                    "f": tp["freq"],
                                    "p": tp["pol"],
                                    "sr": tp["sr"],
                                    "fec": tp["fec"],
                                    "m": tp["mod"],
                                    "q": quality,
                                    "fta": is_fta,
                                    "c": provider[:22],
                                    "l": logo,
                                })
                i += 3
                continue

        i += 1

    return channels


def main():
    logo_map = load_iptv_org_logos()
    lamedb_url = find_lamedb_url()
    print(f"lamedb indiriliyor: {lamedb_url}")
    lamedb_text = fetch_text(lamedb_url, timeout=45)
    print(f"lamedb boyutu: {len(lamedb_text)/1024:.1f} KB")

    channels = parse_lamedb(lamedb_text, logo_map)

    # Türksat 42°E en üstte, sonra diğer uydular
    order_list = [v[0] for v in SAT_MAP.values()]
    sat_order = {}
    for idx, sid in enumerate(order_list):
        if sid not in sat_order:
            sat_order[sid] = idx

    channels.sort(key=lambda x: (sat_order.get(x["s"], 99), x["n"].lower()))

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w", encoding="utf-8") as f:
        json.dump(channels, f, ensure_ascii=False, separators=(",", ":"))

    # Özet istatistik
    by_sat = {}
    for c in channels:
        by_sat[c["sn"]] = by_sat.get(c["sn"], 0) + 1
    tv8_matches = [f"{c['n']} ({c['sn']} {c['f']} {c['p']})" for c in channels if "tv8" in c["n"].lower() or "tv 8" in c["n"].lower()]

    size_kb = os.path.getsize(OUT_PATH) / 1024.0
    with_logos = sum(1 for c in channels if c["l"])
    print(f"\nBASARILI! Toplam {len(channels)} kanal ({with_logos} logolu), {len(by_sat)} uydu -> {size_kb:.1f} KB")
    print("TV8 ornek eslesmeleri:", tv8_matches[:12])


if __name__ == "__main__":
    main()
