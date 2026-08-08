import os

project_path = "/Users/akshaykadam/Documents/Apps/KTM Navigation App Ios/KTMNavigationApp.xcodeproj/project.pbxproj"

with open(project_path, "r") as f:
    content = f.read()

# Add DEVELOPMENT_TEAM = A3XSATPZS9; to ShareExtension build configurations
old_debug = """\t\tE2A0000E2A2EAE2F0000000E /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tCODE_SIGN_STYLE = Automatic;"""

new_debug = """\t\tE2A0000E2A2EAE2F0000000E /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tDEVELOPMENT_TEAM = A3XSATPZS9;"""

old_release = """\t\tE2A0000F2A2EAE2F0000000F /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tCODE_SIGN_STYLE = Automatic;"""

new_release = """\t\tE2A0000F2A2EAE2F0000000F /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tDEVELOPMENT_TEAM = A3XSATPZS9;"""

content = content.replace(old_debug, new_debug).replace(old_release, new_release)

with open(project_path, "w") as f:
    f.write(content)

print("Successfully added DEVELOPMENT_TEAM to ShareExtension configurations!")
