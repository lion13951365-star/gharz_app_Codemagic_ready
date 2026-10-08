from pathlib import Path

root = Path(__file__).resolve().parents[1]
app = root / "android" / "app"

def patch_kts(path: Path) -> None:
    text = path.read_text()
    if 'create("release")' not in text:
        marker = "    buildTypes {"
        signing = """    signingConfigs {
        create("release") {
            if (System.getenv()["CI"].toBoolean()) {
                storeFile = file(requireNotNull(System.getenv("CM_KEYSTORE_PATH")))
                storePassword = requireNotNull(System.getenv("CM_KEYSTORE_PASSWORD"))
                keyAlias = requireNotNull(System.getenv("CM_KEY_ALIAS"))
                keyPassword = requireNotNull(System.getenv("CM_KEY_PASSWORD"))
            }
        }
    }

"""
        text = text.replace(marker, signing + marker, 1)
    text = text.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("release")')
    path.write_text(text)

def patch_groovy(path: Path) -> None:
    text = path.read_text()
    if 'signingConfigs {' not in text:
        marker = "    buildTypes {"
        signing = """    signingConfigs {
        release {
            if (System.getenv()["CI"]) {
                storeFile file(System.getenv()["CM_KEYSTORE_PATH"])
                storePassword System.getenv()["CM_KEYSTORE_PASSWORD"]
                keyAlias System.getenv()["CM_KEY_ALIAS"]
                keyPassword System.getenv()["CM_KEY_PASSWORD"]
            }
        }
    }

"""
        text = text.replace(marker, signing + marker, 1)
    text = text.replace('signingConfig signingConfigs.debug', 'signingConfig signingConfigs.release')
    text = text.replace('signingConfig = signingConfigs.debug', 'signingConfig = signingConfigs.release')
    path.write_text(text)

kts = app / "build.gradle.kts"
groovy = app / "build.gradle"
if kts.exists():
    patch_kts(kts)
elif groovy.exists():
    patch_groovy(groovy)
else:
    raise SystemExit("Android app Gradle file was not generated.")

print("Android release signing configuration prepared.")
