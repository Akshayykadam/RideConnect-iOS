import os

project_path = "/Users/akshaykadam/Documents/Apps/KTM Navigation App Ios/KTMNavigationApp.xcodeproj/project.pbxproj"

with open(project_path, "r") as f:
    content = f.read()

# Fix path to KTMNavigationApp/ShareExtension
content = content.replace('path = ShareExtension;', 'path = KTMNavigationApp/ShareExtension;')

with open(project_path, "w") as f:
    f.write(content)

print("Updated ShareExtension path in project.pbxproj!")
