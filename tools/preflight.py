"""Yayın öncesi kontrol (preflight): oyunu yayınlamadan hemen önce proje klasöründe çalıştır.
    python tools/preflight.py            tüm kontroller (internet gerekir: Roblox varlıkları çevrimiçi doğrulanır)
    python tools/preflight.py --offline  internet kontrollerini atlar
Kontroller: git temiz mi, DEV paneli (sadece Studio'da çalışır), kayıt adı, çekim modu kapalı mı, Robux ile satılan her skin'in
ürün kimliği Catalog.ProductIds'te var mı, Rojo projesi derleniyor mu, check.py + mocktest.py geçiyor mu,
müzik ve rütbe rozeti kimlikleri Roblox'ta var mı (doğru türde), boş ses var mı.
Bu oyunda game pass YOK (sadece skin Developer Product'ları).
Çıkış kodu 0 = hazır (uyarılar olabilir), 1 = en az bir engel var. Studio ayarları (API erişimi, R15, yayın) buradan KONTROL EDİLEMEZ: README 'YAYIN KONTROL LİSTESİ'.
"""
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.stdout.reconfigure(encoding="utf-8", errors="replace")
OFFLINE = "--offline" in sys.argv
results = []  # (durum, ad, ayrıntı)


def report(status, name, detail=""):
    results.append((status, name, detail))
    mark = {"ok": "TAMAM", "warn": "UYARI", "fail": "ENGEL"}[status]
    print(f"[{mark}] {name}" + (f": {detail}" if detail else ""))


def read(rel):
    return io.open(os.path.join(ROOT, rel), encoding="utf-8").read()


def run(cmd, timeout=600):
    return subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)


def get_json(url):
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    return json.load(urllib.request.urlopen(request, timeout=15))


config = read("src/shared/Config.luau")
code_lines = [line for line in config.splitlines() if not line.strip().startswith("--")]
code = "\n".join(code_lines)

# 1) git
git = run(["git", "status", "--porcelain"])
if git.stdout.strip():
    report("fail", "git temiz değil", f"{len(git.stdout.strip().splitlines())} değişiklik commit'lenmemiş")
else:
    log = run(["git", "log", "-1", "--format=%h %s"]).stdout.strip()
    report("ok", "git temiz", log)

# 2) DEV paneli
match = re.search(r"DevTools = \{ Enabled = (true|false)", code)
if match and match.group(1) == "false":
    report("ok", "DEV paneli kapalı (Config.DevTools.Enabled = false)")
else:
    # sunucu (DevTools.allowed) ve istemci (DevPanel) RunService:IsStudio() ister: canlı oyunda remote kurulmaz, panel çıkmaz
    report("warn", "DEV paneli açık", "sadece Studio'da çalışır (IsStudio), canlıda etkisiz")

# 3) kayıt adı
match = re.search(r'StoreName = "([^"]+)"', code)
report("ok" if match else "fail", "Kayıt adı (DataStore)", match.group(1) + " (yayından sonra ASLA değiştirme)" if match else "bulunamadı")

# 4) sıfır kimlikler
# Robux skin ürünleri: kasadan çıkan, ödül/varsayılan olmayan ve nadirliğinin Robux fiyatı olan her skin'in kimliği olmalı
catalog = read("src/shared/Catalog.luau")
robux_by_rarity = {}
rarity_block = re.search(r"Config\.Rarities = \{(.*?)\n\}", code, re.S)
for index, line in enumerate(re.findall(r"^\s*\{ Name = .*$", rarity_block.group(1), re.M) if rarity_block else [], start=1):
    price = re.search(r"Robux = (\d+|nil)", line)
    robux_by_rarity[index] = None if not price or price.group(1) == "nil" else int(price.group(1))
needed = []
for item in re.finditer(r'^\s*\{ id = "(\w+)", kind = "\w+", name = "([^"]+)", rarity = (\d)(.*)$', catalog, re.M):
    item_id, rarity, rest = item.group(1), int(item.group(3)), item.group(4)
    if "crate = true" in rest and "reward" not in rest and "default" not in rest and robux_by_rarity.get(rarity):
        needed.append((item_id, robux_by_rarity[rarity]))
ids_block = re.search(r"Catalog\.ProductIds = \{(.*?)\n\}", catalog, re.S)
have = dict(re.findall(r"^\s*(\w+) = (\d+)", ids_block.group(1), re.M)) if ids_block else {}
missing = [f"{item_id} ({price} R$)" for item_id, price in needed if int(have.get(item_id, "0")) == 0]
if missing:
    report("warn", f"Robux ürünü olmayan skin {len(missing)}/{len(needed)} (Shop'ta 'Coming soon' der)", ", ".join(missing))
else:
    report("ok", f"Robux ile satılan {len(needed)} skin'in ürün kimliği Catalog.ProductIds'te")

match = re.search(r"StudioReadOnly = (true|false)", code)
report("ok" if match and match.group(1) == "false" else "fail", "Çekim modu kapalı (Config.Save.StudioReadOnly = false)", "" if match and match.group(1) == "false" else "false yap")

empty_icons = re.findall(r'Name = "(\w+)",[^\n]*Icon = ""', code)
if empty_icons:
    report("warn", "Rütbe rozeti görseli boş (renkli daire çizilir)", ", ".join(empty_icons))
else:
    report("ok", "Bütün rütbe rozetlerinin görseli var (Config.Ranks Icon)")
empty_sounds = re.findall(r'^\t(\w+) = \{ Id = ""', code, re.M)
if empty_sounds:
    report("warn", "Boş ses (çalmaz)", ", ".join(empty_sounds))

# Yerleşik içerik (rbxasset://...): Roblox eski dosyaları kaldırabiliyor (2026-10-24: sounds/*.wav yüklenmiyordu).
# Kurulu Roblox'un content klasöründe var mı bakılır (src'deki bütün dosyalarda).
builtin = set()
for folder, _, files in os.walk("src"):
    for name in files:
        if name.endswith(".luau"):
            builtin.update(re.findall(r'"rbxasset://([^"]+)"', read(os.path.join(folder, name))))
versions = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Roblox", "Versions")
# Sadece TAM kurulumlara bakılır (exe'si olan): güncelleme sırasında yarım inmiş klasör sahte ENGEL veriyordu (2026-11-10).
# Oyuncular Player ile oynadığı için önce Player kurulumu, yoksa Studio.
def installs(exe):
    found = [os.path.join(versions, entry) for entry in (os.listdir(versions) if os.path.isdir(versions) else [])]
    found = [path for path in found if os.path.exists(os.path.join(path, exe)) and os.path.isdir(os.path.join(path, "content"))]
    return sorted(found, key=os.path.getmtime, reverse=True)


complete = installs("RobloxPlayerBeta.exe") + installs("RobloxStudioBeta.exe")
content = os.path.join(complete[0], "content") if complete else None
if not content:
    report("warn", "Yerleşik içerik denetlenemedi (Roblox kurulumu bulunamadı)", ", ".join(sorted(builtin)))
else:
    missing = sorted(path for path in builtin if not os.path.exists(os.path.join(content, path)))
    report("fail" if missing else "ok", f"Yerleşik içerik dosyaları ({len(builtin)} adet)", ("Roblox'ta YOK: " + ", ".join(missing)) if missing else "hepsi kurulu Roblox'ta var")

# 5) Rojo derlemesi
rojo = shutil.which("rojo")
if rojo:
    temp = tempfile.mkdtemp(prefix="preflight_")
    try:
        build = run([rojo, "build", "default.project.json", "-o", os.path.join(temp, "game.rbxlx")])
        size = os.path.getsize(os.path.join(temp, "game.rbxlx")) // 1024 if os.path.exists(os.path.join(temp, "game.rbxlx")) else 0
        if build.returncode == 0:
            report("ok", "Rojo projesi derleniyor", f"{size} KB")
        else:
            report("fail", "Rojo derlenemedi", (build.stderr or build.stdout).strip()[-300:])
    finally:
        shutil.rmtree(temp, ignore_errors=True)
else:
    report("warn", "rojo bulunamadı (derleme denenmedi)")

# 6) sözdizimi ve mantık testleri
check = run([sys.executable, "tools/check.py"])
report("ok" if check.returncode == 0 and " 0 sorun" in check.stdout else "fail", "check.py (luau-analyze)", check.stdout.strip().splitlines()[-1] if check.stdout.strip() else "çıktı yok")
mock = run([sys.executable, "tools/mocktest.py"])
last = mock.stdout.strip().splitlines()[-1] if mock.stdout.strip() else ""
report("ok" if mock.returncode == 0 and last.startswith("0 test") else "fail", "mocktest.py (mantık testleri)", last)

# 7) Roblox'ta doğrulama
if OFFLINE:
    report("warn", "Çevrimiçi kontroller atlandı (--offline)")
else:
    try:
        groups = {}
        # Ranks: yüklenen rozet görselleri (Image 1 / Decal 13); Music: APM sesleri (Audio 3);
        # Sounds: yerleşik rbxasset:// kontrol gerekmez, rbxassetid:// olanlar (motor sesi) Audio olmalı
        for name, kinds in (("Ranks", (1, 13)), ("Icons", (1, 13)), ("Music", (3,)), ("Sounds", (3,))):
            block = re.search(rf"Config\.{name} = \{{.*?\n\}}", code, re.S)
            ids = sorted(set(re.findall(r"rbxassetid://(\d{9,})|\b(\d{12,})\b", block.group(0)))) if block else []
            flat = sorted({a or b for a, b in ids})
            groups[name] = (flat, kinds)
        # Harita oylama fotoğrafları (Maps[..].Preview)
        previews = sorted(set(re.findall(r'Preview = "rbxassetid://(\d+)"', read("src/shared/Maps.luau"))))
        groups["Maps Preview"] = (previews, (1, 13))
        for name, (ids, kinds) in groups.items():
            bad = []
            for asset in ids:
                try:
                    details = get_json(f"https://economy.roblox.com/v2/assets/{asset}/details")
                    if details.get("AssetTypeId") not in kinds:
                        bad.append(f"{asset} (tür {details.get('AssetTypeId')})")
                except Exception as error:  # noqa: BLE001
                    bad.append(f"{asset} ({error})")
            report("fail" if bad else "ok", f"Roblox varlıkları: {name} ({len(ids)} adet)", ", ".join(bad) if bad else "hepsi var, doğru türde")

        report("warn", "Developer Product fiyatları okunamaz (Roblox giriş ister)", "Creator Hub'da elle kontrol et (README'deki ürün listesi)")
    except Exception as error:  # noqa: BLE001
        report("warn", "Çevrimiçi kontrol yapılamadı", str(error))

fails = sum(1 for status, _, _ in results if status == "fail")
warns = sum(1 for status, _, _ in results if status == "warn")
print(f"\nSonuç: {'HAZIR' if fails == 0 else 'ENGEL VAR'} ({fails} engel, {warns} uyarı)")
sys.exit(1 if fails else 0)
