# Google Play Store Publishing Checklist (2026–2027)

1. **Target API 36 (Android 16)**: Pre-configured in `android/app/build.gradle.kts` (`compileSdk = 36`, `targetSdk = 36`).
2. **16 KB Page-Size Alignment**: `packaging.jniLibs.useLegacyPackaging = false` + ONNX Runtime 1.32.0 + Flutter 3.50+.
3. **Data Safety**: 100% on-device AI processing (ML Kit + ONNX Runtime + Material HCT). Declare **No user data collected or shared**.
4. **Sign & Build `.aab`**:
   ```bash
   keytool -genkey -v -keystore ~/magicwall3d-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias magicwall3d
   flutter build appbundle --release
   ```
