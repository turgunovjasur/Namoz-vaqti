"""Build and sign the universal APK with Android SDK 35 and a JDK 17+."""
import argparse
import os
import secrets
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ANDROID = Path(__file__).resolve().parent
ROOT = ANDROID.parent
SHARED = ROOT / "shared/yordamchi_content"
IOS = ROOT / "ios/Qori"


def run(*args):
    subprocess.run([str(arg) for arg in args], check=True)


def signing_files(java):
    """Keep a stable signing identity across releases and never package private keys."""
    private = ANDROID / ".signing"
    private.mkdir(mode=0o700, exist_ok=True)
    key = private / "yordamchi.p12"
    password = private / "password"
    if key.exists() != password.exists():
        raise SystemExit("Restore the missing file from the release signing backup.")
    if not key.exists():
        fd = os.open(password, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "w") as target:
            target.write(secrets.token_urlsafe(40) + "\n")
        run(java / "keytool", "-genkeypair", "-keystore", key, "-alias", "yordamchi",
            "-storetype", "PKCS12", "-storepass:file", password,
            "-keyalg", "RSA", "-keysize", "3072", "-validity", "10000",
            "-dname", "CN=Yordamchi Android")
        key.chmod(0o600)
    return key, password


def build(sdk, java, output):
    tools = sdk / "build-tools/35.0.0"
    platform = sdk / "platforms/android-35/android.jar"
    missing = [p for p in (tools/"aapt2", tools/"d8", platform, java/"javac") if not p.exists()]
    if missing:
        raise SystemExit("Missing build dependencies: " + ", ".join(map(str, missing)))
    os.environ["JAVA_HOME"] = str(java.parent)
    os.environ["PATH"] = str(java) + os.pathsep + os.environ["PATH"]
    builddir = ANDROID / "build"
    builddir.mkdir(exist_ok=True)
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=builddir) as temp:
        work = Path(temp)
        res = work / "res"
        shutil.copytree(ANDROID / "res", res)
        (res/"raw").mkdir()
        chime = IOS / "Resources/prayer-chime.wav"
        shutil.copyfile(chime, res/"raw/prayer_chime.wav")
        assets = work/"assets"
        shutil.copytree(ANDROID / "assets",assets)
        shutil.copyfile(chime, assets/"prayer-chime.wav")
        for group in ("books", "prayer", "fonts"):
            shutil.copytree(SHARED/group, assets/"content"/group)
        (assets/"content/ios").mkdir()
        shutil.copyfile(IOS/"Resources/bukhari-chapters.json",assets/"content/ios/bukhari-chapters.json")
        run(sys.executable, ANDROID/"prepare_reading.py", assets)
        for part in ("classes","gen","dex"):
            (work/part).mkdir()
        run(tools/"aapt2","compile","--dir",res,"-o",work/"resources.zip")
        run(tools/"aapt2","link","-I",platform,"--manifest",ANDROID/"AndroidManifest.xml","--java",work/"gen",
            "-o",work/"program.apk",work/"resources.zip")
        sources = sorted((ANDROID/"src").rglob("*.java")) + sorted((work/"gen").rglob("*.java"))
        run(java/"javac","--release","8","-encoding","UTF-8","-classpath",platform,"-d",work/"classes",*sources)
        with zipfile.ZipFile(work/"classes.jar","w") as jar:
            for cls in (work/"classes").rglob("*.class"):
                jar.write(cls,cls.relative_to(work/"classes"))
        run(tools/"d8","--release","--min-api","26","--lib",platform,"--output",work/"dex",work/"classes.jar")
        with zipfile.ZipFile(work/"program.apk","a") as apk:
            apk.write(work/"dex/classes.dex","classes.dex",zipfile.ZIP_DEFLATED)
            for path in sorted(assets.rglob("*")):
                if path.is_file() and not any(part.startswith(".") for part in path.relative_to(assets).parts):
                    mode = zipfile.ZIP_STORED if path.suffix in {".woff",".png",".pdf"} else zipfile.ZIP_DEFLATED
                    apk.write(path,"assets/"+path.relative_to(assets).as_posix(),mode)
        aligned = work/"aligned.apk"
        run(tools/"zipalign","-f","-p","4",work/"program.apk",aligned)
        key,password = signing_files(java)
        signed = work/"signed.apk"
        run(tools/"apksigner","sign","--ks",key,"--ks-key-alias","yordamchi","--ks-pass","file:"+str(password),
            "--v4-signing-enabled","false","--out",signed,aligned)
        run(tools/"apksigner","verify","--verbose",signed)
        run(tools/"zipalign","-c","-p","4",signed)
        os.replace(signed,output)
    print(f"{output} ({output.stat().st_size:,} bytes)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sdk", type=Path, default=os.getenv("ANDROID_HOME") or os.getenv("ANDROID_SDK_ROOT") or Path.home()/"Library/Android/sdk")
    parser.add_argument("--jdk", type=Path, default=os.getenv("JAVA_HOME"), required=not bool(os.getenv("JAVA_HOME")))
    parser.add_argument("--output", type=Path, default=ROOT/"output/android/Yordamchi-1.1.apk")
    args = parser.parse_args()
    build(args.sdk.resolve(), args.jdk.resolve()/"bin", args.output.resolve())
