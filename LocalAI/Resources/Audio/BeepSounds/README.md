# Beep Sounds Directory

This directory contains 13 sound files from the **rse/soundfx** GitHub library.

## Files
- **6 Beep sounds**: beep1.mp3 - beep6.mp3
- **7 Click sounds**: click1.mp3 - click7.mp3

## License
All sounds are Creative Commons licensed:
- **CC0** (Public Domain): beep4, beep5, beep6, click3, click4, click6, click7
- **CC-BY-3.0** (Attribution): beep1, beep2, beep3, click1, click2, click5

## Source
- GitHub: https://github.com/rse/soundfx
- Original sounds from FreeSound.org

## Xcode Setup

**IMPORTANT:** This folder must be added to Xcode as a **folder reference** (blue folder), not as a group.

### How to add:
1. In Xcode, right-click on the `tts` folder
2. Select "Add Files to 'tts'..."
3. Navigate to this `BeepSounds` directory
4. **Check "Create folder references"** (NOT "Create groups")
5. Ensure your app target is selected
6. Click "Add"

The folder should appear **blue** in Xcode's project navigator.

### Why folder reference?
- BeepGenerator loads files using: `Bundle.main.url(forResource:withExtension:subdirectory:)`
- The `subdirectory` parameter requires the folder to be a **folder reference** in the bundle
- Without this, the app won't find the MP3 files at runtime

## Usage

```swift
let generator = BeepGenerator()
generator.playBeep(.beep1) {
    print("Beep finished!")
}
```
