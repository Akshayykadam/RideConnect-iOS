import os

project_path = "/Users/akshaykadam/Documents/Apps/KTM Navigation App Ios/KTMNavigationApp.xcodeproj/project.pbxproj"

with open(project_path, "r") as f:
    content = f.read()

# Fix PBXFileReference paths to be relative to project root
content = content.replace(
    'E2A000012A2EAE2F00000001 /* ShareViewController.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ShareViewController.swift; sourceTree = "<group>"; };',
    'E2A000012A2EAE2F00000001 /* ShareViewController.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "KTMNavigationApp/ShareExtension/ShareViewController.swift"; sourceTree = SOURCE_ROOT; };'
)

content = content.replace(
    'E2A000022A2EAE2F00000002 /* Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; };',
    'E2A000022A2EAE2F00000002 /* Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = "KTMNavigationApp/ShareExtension/Info.plist"; sourceTree = SOURCE_ROOT; };'
)

with open(project_path, "w") as f:
    f.write(content)

print("Updated PBXFileReference paths to SOURCE_ROOT!")
