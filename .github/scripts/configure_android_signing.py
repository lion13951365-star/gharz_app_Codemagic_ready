from pathlib import Path
import re

gradle_file = Path("android/app/build.gradle.kts")
if not gradle_file.exists():
    raise SystemExit("android/app/build.gradle.kts was not generated")

source = gradle_file.read_text(encoding="utf-8")
if "val keystoreProperties" in source:
    raise SystemExit("Release signing appears to be configured already; refusing to patch twice.")

source = "import java.io.FileInputStream\nimport java.util.Properties\n\n" + source
android_marker = "android {"
if android_marker not in source:
    raise SystemExit("Could not find the android block in generated Gradle file.")

properties_block = """val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (!keystorePropertiesFile.exists()) {
    throw GradleException("Missing android/key.properties for persistent release signing")
}
keystoreProperties.load(FileInputStream(keystorePropertiesFile))

"""
signing_block = """android {
    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = file(keystoreProperties["storeFile"] as String)
            storePassword = keystoreProperties["storePassword"] as String
            enableV1Signing = true
            enableV2Signing = true
        }
    }
"""
source = source.replace(android_marker, properties_block + signing_block, 1)

debug_signing = 'signingConfig = signingConfigs.getByName("debug")'
if debug_signing in source:
    source = source.replace(debug_signing, 'signingConfig = signingConfigs.getByName("release")')
else:
    match = re.search(r'(buildTypes\s*\{\s*release\s*\{)', source)
    if not match:
        raise SystemExit("Could not find release build type in generated Gradle file.")
    source = source[:match.end()] + '\n            signingConfig = signingConfigs.getByName("release")' + source[match.end():]

gradle_file.write_text(source, encoding="utf-8")
print("Configured persistent release signing.")
