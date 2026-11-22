"""Mantık testi (mock Roblox): oyunun Luau kodunu Roblox'suz, resmi `luau.exe` ile ÇALIŞTIRIR.
Kullanım (proje klasöründe): python tools/mocktest.py

Ne yapar: src/shared, src/server ve src/client'taki TÜM modülleri geçici bir klasöre kopyalar (require yolları dosyaya çevrilir, Roblox globalleri
tools/mocktest/stubs.luau ve cstubs.luau'daki taklitlerle değiştirilir) ve tools/mocktest/tests/*.luau testlerini koşturur:
  boottest         init.server tüm sunucu modülleriyle açılıyor mu (labirent kurulumu, remote'lar) + oyuncu girişi/çıkışı
  mazetest         haritalar kurallara uyuyor mu (kenar, doğma, bağlantı, küçülme), çarpışma/halka/itme hesapları
  shotstest        hesaplaşma isabeti: düz mermi, duvar, ilk tankta durma, karşılıklı vuruş
  matchtest        Match durum makinesi: fazlar, gizlilik, hareket doğrulaması, ateş kilidi, eleme/sıra, küçülme, çıkan oyuncu, berabere
  bottest          bot adları, zorluk kuralı, bot beyni (duvar/hız, isabet oranı seviyeye göre), 4 botlu maçlar biter
  progressiontest  puan (Elo), rütbe, XP/seviye/Coin, sezon hesapları
  savetest         kayıt: oturum kilidi, göç, yükleme hatasında kaydetmeme, sezon devri, maç sonucu
  shoptest         katalog, kasa oranları (40000 çekiliş), envanter kuralları, Shop istekleri, Robux makbuzu
  devtest          DEV komutları: canlıda kapalı, kayıt komutları, maç komutları (faz atla, kazan, kaybet)
  matchmakertest   eşleştirme: puan aralığı, dolu maç, bot doldurma, sunucular arası akış (MemoryStore/Teleport taklidi)
  clienttest       init.client açılıyor mu + bir maçın bütün sunucu olayları ve kare döngüsü hatasız işleniyor mu
YAKALAR: Luau mantık hataları (nil indeksleme, yanlış değişken/alan, çökme). YAKALAMAZ: Roblox özellik/enum adı yanlışları ve görünüm; onlar Studio'da görülür.
luau.exe: %USERPROFILE%/.luau/luau.exe (luau-analyze ile aynı zip, https://github.com/luau-lang/luau/releases).
"""
import io
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOCK = os.path.join(ROOT, "tools", "mocktest")
LUAU = os.path.join(os.path.expanduser("~"), ".luau", "luau.exe")

SERVER_PRELUDE = (
    'local S = require("./stubs")\n'
    "local Color3, Vector3, Vector2, Enum, Random, Instance, task, warn, game, workspace = "
    "S.Color3, S.Vector3, S.Vector2, S.Enum, S.Random, S.Instance, S.task, S.warn, S.game, S.workspace\n"
    "local UDim2, UDim, CFrame, NumberSequence, NumberSequenceKeypoint, ColorSequence, NumberRange, TweenInfo = "
    "S.UDim2, S.UDim, S.CFrame, S.NumberSequence, S.NumberSequenceKeypoint, S.ColorSequence, S.NumberRange, S.TweenInfo\n"
    "local ColorSequenceKeypoint, Rect, Ray, Region3, PhysicalProperties, OverlapParams, RaycastParams, DateTime, BrickColor, Font, Axes, Faces = "
    "S.G, S.G, S.G, S.G, S.G, S.G, S.G, S.G, S.G, S.G, S.G, S.G\n"
)
CLIENT_PRELUDE = SERVER_PRELUDE.replace('require("./stubs")', 'require("../cstubs")')


def module_names(folder, skip):
    names = []
    for name in os.listdir(os.path.join(ROOT, "src", folder)):
        if name.endswith(".luau") and name != skip:
            names.append(name[: -len(".luau")])
    return sorted(names)


CLIENT_TESTS = ("clienttest.luau",)  # istemci taklidiyle (c klasöründe) koşan testler
SHARED = module_names("shared", "")
SERVER = module_names("server", "init.server.luau")  # init.server 'serverMain' olarak ayrıca kurulur
CLIENT = module_names("client", "init.client.luau")  # init.client 'clientMain' olarak ayrıca kurulur

# init.client: 'script:FindFirstChild(isim)' ve 'require(modül örneği)' kalıpları için küçük bir kabuk
CLIENT_SHIM = (
    "S.localPlayer:SetAttribute('LoadingActive', true)\n"  # yükleme ekranı yedeği testte çalışmasın (gerçek bekleme döngüleri taklitte sonsuza dek döner)
    "local KNOWN = { " + ", ".join(f"{name} = true" for name in CLIENT) + " }\n"
    "local script = { FindFirstChild = function(_, name) if KNOWN[name] then return { _modname = name } end return nil end }\n"
    "local realRequire = require\n"
    "local function require(target)\n"
    '\tif type(target) == "table" and rawget(target, "_modname") then return realRequire("./" .. target._modname) end\n'
    "\treturn realRequire(target)\n"
    "end\n"
)


def convert(source):
    """Roblox'a özgü require biçimlerini dosya yoluna çevirir."""
    source = re.sub(r"pcall\(require, script(?:\.Parent)?\.(\w+)\)", r'pcall(require, "./\1")', source)
    source = re.sub(r"require\(script\.Parent\.(\w+)\)", r'require("./\1")', source)
    source = re.sub(r"require\(script\.(\w+)\)", r'require("./\1")', source)
    source = re.sub(r'require\(Shared:WaitForChild\("(\w+)"\)\)', r'require("./\1")', source)
    source = re.sub(r'require\(ReplicatedStorage:WaitForChild\("Shared"\):WaitForChild\("(\w+)"\)\)', r'require("./\1")', source)
    return source


def write(path, text):
    with io.open(path, "w", encoding="utf-8", newline="") as handle:
        handle.write(text)


def read(*parts):
    with io.open(os.path.join(ROOT, *parts), encoding="utf-8") as handle:
        return handle.read()


def build(target):
    os.makedirs(os.path.join(target, "c"), exist_ok=True)
    for name in ("stubs.luau", "cstubs.luau"):
        shutil.copy(os.path.join(MOCK, name), os.path.join(target, name))
    for folder, names, prelude, subdir in (
        ("shared", SHARED, SERVER_PRELUDE, ""),
        ("server", SERVER, SERVER_PRELUDE, ""),
        ("shared", SHARED, CLIENT_PRELUDE, "c"),
        ("client", CLIENT, CLIENT_PRELUDE, "c"),
    ):
        for name in names:
            write(os.path.join(target, subdir, name + ".luau"), prelude + convert(read("src", folder, name + ".luau")))
    # Ana betikler modül gibi koşturulur (en sona 'return true')
    write(os.path.join(target, "serverMain.luau"), SERVER_PRELUDE + convert(read("src", "server", "init.server.luau")) + "\nreturn true\n")
    write(os.path.join(target, "c", "clientMain.luau"), CLIENT_PRELUDE + CLIENT_SHIM + convert(read("src", "client", "init.client.luau")) + "\nreturn true\n")
    tests = os.path.join(MOCK, "tests")
    for name in os.listdir(tests):
        destination = os.path.join(target, "c" if name in CLIENT_TESTS else "", name)
        shutil.copy(os.path.join(tests, name), destination)


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if not os.path.exists(LUAU):
        print(f"[uyarı] luau.exe bulunamadı: {LUAU}")
        return 2
    target = tempfile.mkdtemp(prefix="mocktest_")
    failed = 0
    try:
        build(target)
        for name in sorted(os.listdir(os.path.join(MOCK, "tests"))):
            cwd = os.path.join(target, "c") if name in CLIENT_TESTS else target
            result = subprocess.run([LUAU, name], capture_output=True, text=True, encoding="utf-8", errors="replace", cwd=cwd, timeout=120)
            lines = (result.stdout + result.stderr).splitlines()
            gaps = ("mock gap",
                    # oturum kilidi testlerinin BEKLENEN uyarıları (kilit bekleme/devralma ve sahte DataStore hatası)
                    "still locked by another server", "taken over by another server", "mock datastore failure", "enqueue failed", "teleport failed",
                    # savetest.luau'nun BEKLENEN kayıt uyarıları (yükleme hatası, kaydetmeme)
                    "Load failed", "could not be loaded", "Could not save")
            output = chr(10).join(line for line in lines if not any(gap in line for gap in gaps))
            bad = result.returncode != 0 or re.search(r"ERROR|WARN\b|attempt to|stacktrace|Error opening|failures:\s+[1-9]", output)
            print(f"{'HATA ' if bad else 'tamam'}  {name}")
            if os.environ.get("MOCK_VERBOSE") and not bad:
                for line in output.splitlines():
                    print("      " + line[:220])  # MOCK_VERBOSE=1: geçen testin çıktısı da (ör. bot isabet oranı)
            if bad:
                failed += 1
                # Hata iletisi (assert metni) 'stacktrace' satırından ÖNCE gelir: o satırdan bir önceki satır da gösterilir
                shown = output.splitlines()
                for index, line in enumerate(shown):
                    if re.search(r"ERROR|WARN\b|attempt to|stacktrace|Error opening|failures:", line):
                        if "stacktrace" in line and index > 0:
                            print("      " + shown[index - 1][:300])
                        print("      " + line[:220])
    finally:
        shutil.rmtree(target, ignore_errors=True)
    print(f"{failed} test başarısız")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
