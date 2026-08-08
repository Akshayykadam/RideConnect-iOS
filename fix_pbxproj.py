import os

project_path = "/Users/akshaykadam/Documents/Apps/KTM Navigation App Ios/KTMNavigationApp.xcodeproj/project.pbxproj"

with open(project_path, "r") as f:
    content = f.read()

# Fix path of ShareExtension group
content = content.replace("path = KTMNavigationApp/ShareExtension;", "path = ShareExtension;")

with open(project_path, "w") as f:
    f.write(content)

print("Updated group path for ShareExtension!")
