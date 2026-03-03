#!/usr/bin/env python3
"""
Simple script to add espeak files to Xcode project
Edits project.pbxproj directly
"""

import uuid
import re

project_file = "tts.xcodeproj/project.pbxproj"

# Read project file
with open(project_file, 'r') as f:
    content = f.read()

# Generate UUIDs for new files
def new_uuid():
    return uuid.uuid4().hex[:24].upper()

# Find the target
target_match = re.search(r'\/\* tts \*\/ = \{[^}]+isa = PBXNativeTarget;[^}]+buildPhases = \([^)]+\);', content)
if not target_match:
    print("❌ Could not find target")
    exit(1)

# Files to add
files_to_add = [
    ('EspeakWrapper.h', 'header'),
    ('EspeakWrapper.m', 'source'),
    ('tts-Bridging-Header.h', 'header'),
    ('Phonemizer.swift', 'source'),
]

# Check if files are already in project
for filename, file_type in files_to_add:
    if filename in content:
        print(f"✓ {filename} already in project")
    else:
        print(f"✗ {filename} not in project - needs to be added")

# Check framework
if 'espeak-ng.xcframework' in content:
    print("✓ espeak-ng.xcframework already in project")
else:
    print("✗ espeak-ng.xcframework not in project - needs to be added")

# Check bundle
if 'EspeakResources.bundle' in content:
    print("✓ EspeakResources.bundle already in project")
else:
    print("✗ EspeakResources.bundle not in project - needs to be added")

# Check bridging header setting
if 'SWIFT_OBJC_BRIDGING_HEADER' in content:
    print("✓ Bridging header setting exists")
else:
    print("✗ Bridging header setting not found - needs to be added")

print("\n💡 Recommendation: Add files manually in Xcode for best results")
print("   Or I can generate the necessary XML entries to paste into project.pbxproj")
