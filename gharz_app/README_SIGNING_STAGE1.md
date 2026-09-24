# Stage 1 - Permanent Android signing

- Version bumped to 0.1.0+3.
- The release Keystore must be selected in Codemagic Android code signing.
- Do NOT commit the .jks file, passwords, or key.properties to GitHub.
- All future release builds must use the same Keystore and a higher versionCode.
