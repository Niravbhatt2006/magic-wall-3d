# Install & Test Magic Wall 3D v2.0 on Your Galaxy S23 Ultra

## Fastest Option (Zero SDK Setup on Your PC — Free GitHub Cloud Build)
1. Create a free repository on GitHub (private or public) and upload the contents of `magic_wall_3d_v2/`.
2. Open the **Actions** tab → click **Build Magic Wall 3D v2.0 APK & Play Store AAB** → click **Run workflow**.
3. Wait ~3–4 minutes. Download the **`MagicWall3D-v2.0-S23Ultra-APK`** artifact directly on your Galaxy S23 Ultra, unzip it, and tap `app-release.apk` to install!

## Local Option (Windows Laptop with Flutter SDK + USB Cable)
1. Enable **USB Debugging** on your Galaxy S23 Ultra (*Settings → Developer Options → USB Debugging*).
2. Double-click **`build_and_install_s23_ultra.bat`**.
3. It generates the Gradle wrapper, fetches dependencies, compiles `app-release.apk` (arm64-v8a), and installs it directly onto your phone via ADB.

## Device Testing Checklist Before Google Play Upload
1. **2.5D Depth & Tilt Parallax**: Import a portrait, scooter/vehicle, or architecture shot. Tilt your phone—verify smooth 2.5D volume shift and zero border clipping.
2. **Real-Time 3D Normal Relighting & Ambient Lux**: Move from a bright room to a dim room and tilt the phone—confirm the virtual studio specular sheen intensifies cleanly in dim light.
3. **Touch / S-Pen Ripple**: Apply the **120Hz AGSL Live Wallpaper** (`Apply 120Hz AGSL 2.5D Live Wallpaper`), then tap or glide your S-Pen across the home/lock screen to see refractive ripples.
4. **One UI 9.0 Lock Screen Depth**:
   - **Mode A (Live Wallpaper)**: Open *Samsung Good Lock → LockStar* and shrink/hide the stock clock so Magic Wall 3D's depth clock renders cleanly behind your subject.
   - **Mode B (Ultra HDR + LockStar Cutout)**: Tap **Export Ultra HDR + LockStar PNG Cutout** and check `Gallery → Pictures/MagicWall3D` for the Ultra HDR JPEG (watch bright highlights glow on the 1750-nit AMOLED!) + transparent PNG cutout.
5. **Optional Depth Anything V2 NPU Upgrade**:
   - Download `model_quantized.onnx` from `https://huggingface.co/onnx-community/depth-anything-v2-small-ONNX`, rename it to `depth_anything_v2_small.onnx`, and push it via ADB:
     ```bash
     adb push depth_anything_v2_small.onnx /sdcard/Download/
     ```
     Or bundle it into `files/models/depth_anything_v2_small.onnx`—the app automatically switches from `MLKit-ContinuousDepth` to `DepthAnythingV2-NPU` on Snapdragon Hexagon NPU!

## Publishing to Google Play Store
- Sign the release bundle by creating `android/key.properties` with your upload keystore (see `PLAY_STORE_RELEASE_GUIDE.md`).
- Run `flutter build appbundle --release` and upload `build/app/outputs/bundle/release/app-release.aab` to Play Console.
- Compliant with Google Play's **Android 16 (API 36)** target requirement, **16 KB page-size alignment**, and **zero invasive storage permissions**.
