"""Simülasyonlar: tools/sim/<ad>.luau'yu oyunun gerçek modülleriyle (mocktest kurulumu) çalıştırır.
Kullanım (proje klasöründe): py tools/simulate.py [economy|balance]   (varsayılan economy)
balance: her haritada botlu maçlar; doğma adaleti, tur sayısı, güçlerin etkisi.
economy:
Ölçer: ilk kasa (hedef 3-5 maç), ilk Epic veya üstü (hedef ~1 saat), bütün Common+Rare skin'ler (hedef ~10 saat).
Ayar: Config.Crates.Price, Config.Progression (Coin/XP), Config.Rarities (Refund, Weight).
"""
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import mocktest  # noqa: E402


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    target = tempfile.mkdtemp(prefix="simulate_")
    try:
        mocktest.build(target)
        name = (sys.argv[1] if len(sys.argv) > 1 else "economy") + ".luau"
        shutil.copy(os.path.join(ROOT, "tools", "sim", name), os.path.join(target, name))
        result = subprocess.run([mocktest.LUAU, name], cwd=target, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600)
        print(result.stdout.strip())
        if result.returncode != 0 or "DONE" not in result.stdout:
            print(result.stderr.strip())
            return 1
    finally:
        shutil.rmtree(target, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
