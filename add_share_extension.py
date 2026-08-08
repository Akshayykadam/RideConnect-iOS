import os

project_path = "/Users/akshaykadam/Documents/Apps/KTM Navigation App Ios/KTMNavigationApp.xcodeproj/project.pbxproj"

with open(project_path, "r") as f:
    content = f.read()

# Check if already added
if "RideConnectShareExtension" in content:
    print("Already added RideConnectShareExtension target!")
    exit(0)

# Section inserts
file_ref_section = """\t\tE2A000012A2EAE2F00000001 /* ShareViewController.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ShareViewController.swift; sourceTree = "<group>"; };
\t\tE2A000022A2EAE2F00000002 /* Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; };
\t\tE2A000032A2EAE2F00000003 /* RideConnectShareExtension.appex */ = {isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = RideConnectShareExtension.appex; sourceTree = BUILT_PRODUCTS_DIR; };
"""

build_file_section = """\t\tE2A000042A2EAE2F00000004 /* ShareViewController.swift in Sources */ = {isa = PBXBuildFile; fileRef = E2A000012A2EAE2F00000001 /* ShareViewController.swift */; };
\t\tE2A000052A2EAE2F00000005 /* RideConnectShareExtension.appex in Embed App Extensions */ = {isa = PBXBuildFile; fileRef = E2A000032A2EAE2F00000003 /* RideConnectShareExtension.appex */; settings = {ATTRIBUTES = (RemoveHeadersOnCopy, ); }; };
"""

sources_phase = """\t\tE2A000062A2EAE2F00000006 /* Sources */ = {
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\tE2A000042A2EAE2F00000004 /* ShareViewController.swift in Sources */,
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
"""

frameworks_phase = """\t\tE2A000072A2EAE2F00000007 /* Frameworks */ = {
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
"""

resources_phase = """\t\tE2A000082A2EAE2F00000008 /* Resources */ = {
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
"""

embed_phase = """\t\tE2A000092A2EAE2F00000009 /* Embed App Extensions */ = {
\t\t\tisa = PBXCopyFilesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tdstPath = "";
\t\t\tdstSubfolderSpec = 13;
\t\t\tfiles = (
\t\t\t\tE2A000052A2EAE2F00000005 /* RideConnectShareExtension.appex in Embed App Extensions */,
\t\t\t);
\t\t\tname = "Embed App Extensions";
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
"""

share_group = """\t\tE2A0000D2A2EAE2F0000000D /* ShareExtension */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\tE2A000012A2EAE2F00000001 /* ShareViewController.swift */,
\t\t\t\tE2A000022A2EAE2F00000002 /* Info.plist */,
\t\t\t);
\t\t\tpath = ShareExtension;
\t\t\tsourceTree = "<group>";
\t\t};
"""

native_target = """\t\tE2A0000A2A2EAE2F0000000A /* RideConnectShareExtension */ = {
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = E2A000102A2EAE2F00000010 /* Build configuration list for PBXNativeTarget "RideConnectShareExtension" */;
\t\t\tbuildPhases = (
\t\t\t\tE2A000062A2EAE2F00000006 /* Sources */,
\t\t\t\tE2A000072A2EAE2F00000007 /* Frameworks */,
\t\t\t\tE2A000082A2EAE2F00000008 /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = RideConnectShareExtension;
\t\t\tproductName = RideConnectShareExtension;
\t\t\tproductReference = E2A000032A2EAE2F00000003 /* RideConnectShareExtension.appex */;
\t\t\tproductType = "com.apple.product-type.app-extension";
\t\t};
"""

container_proxy = """\t\tE2A0000B2A2EAE2F0000000B /* PBXContainerItemProxy */ = {
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = F1F001B62A2EAE2F00000000 /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = E2A0000A2A2EAE2F0000000A;
\t\t\tremoteInfo = RideConnectShareExtension;
\t\t};
"""

target_dependency = """\t\tE2A0000C2A2EAE2F0000000C /* PBXTargetDependency */ = {
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = E2A0000A2A2EAE2F0000000A /* RideConnectShareExtension */;
\t\t\ttargetProxy = E2A0000B2A2EAE2F0000000B /* PBXContainerItemProxy */;
\t\t};
"""

build_config = """\t\tE2A0000E2A2EAE2F0000000E /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = KTMNavigationApp/ShareExtension/Info.plist;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t\t"@executable_path/../../Frameworks",
\t\t\t\t);
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.akshayysk.rideconnect.ShareExtension;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSKIP_INSTALL = YES;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t};
\t\t\tname = Debug;
\t\t};
\t\tE2A0000F2A2EAE2F0000000F /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = KTMNavigationApp/ShareExtension/Info.plist;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t\t"@executable_path/../../Frameworks",
\t\t\t\t);
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.akshayysk.rideconnect.ShareExtension;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSKIP_INSTALL = YES;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t};
\t\t\tname = Release;
\t\t};
\t\tE2A000102A2EAE2F00000010 /* Build configuration list for PBXNativeTarget "RideConnectShareExtension" */ = {
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\tE2A0000E2A2EAE2F0000000E /* Debug */,
\t\t\t\tE2A0000F2A2EAE2F0000000F /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t};
"""

# Modify content
content = content.replace("/* Begin PBXBuildFile section */", "/* Begin PBXBuildFile section */\n" + build_file_section)
content = content.replace("/* Begin PBXFileReference section */", "/* Begin PBXFileReference section */\n" + file_ref_section)
content = content.replace("/* Begin PBXGroup section */", "/* Begin PBXGroup section */\n" + share_group)

# Add group reference to main KTMNavigationApp group
content = content.replace("F1F001D42A2EAE2F00000000 /* App */,", "F1F001D42A2EAE2F00000000 /* App */,\n\t\t\t\tE2A0000D2A2EAE2F0000000D /* ShareExtension */,")

# Add appex to Products group
content = content.replace("F1F001C22A2EAE2F00000000 /* KTMNavigationApp.app */,", "F1F001C22A2EAE2F00000000 /* KTMNavigationApp.app */,\n\t\t\t\tE2A000032A2EAE2F00000003 /* RideConnectShareExtension.appex */,")

# Add phases
content = content.replace("/* Begin PBXSourcesBuildPhase section */", "/* Begin PBXSourcesBuildPhase section */\n" + sources_phase)
content = content.replace("/* Begin PBXFrameworksBuildPhase section */", "/* Begin PBXFrameworksBuildPhase section */\n" + frameworks_phase)
content = content.replace("/* Begin PBXResourcesBuildPhase section */", "/* Begin PBXResourcesBuildPhase section */\n" + resources_phase + embed_phase)

# Add embed phase to KTMNavigationApp main target
content = content.replace("F1F001C02A2EAE2F00000000 /* Resources */,\n\t\t\t);", "F1F001C02A2EAE2F00000000 /* Resources */,\n\t\t\t\tE2A000092A2EAE2F00000009 /* Embed App Extensions */,\n\t\t\t);")

# Add dependency to main target
content = content.replace("dependencies = (\n\t\t\t);", "dependencies = (\n\t\t\t\tE2A0000C2A2EAE2F0000000C /* PBXTargetDependency */,\n\t\t\t);", 1)

# Add native target
content = content.replace("/* Begin PBXNativeTarget section */", "/* Begin PBXNativeTarget section */\n" + native_target)

# Add container proxy and dependency
content = content.replace("/* Begin PBXProject section */", container_proxy + target_dependency + "/* Begin PBXProject section */")

# Add target to project targets list
content = content.replace("F1F001C12A2EAE2F00000000 /* KTMNavigationApp */,\n\t\t\t);", "F1F001C12A2EAE2F00000000 /* KTMNavigationApp */,\n\t\t\t\tE2A0000A2A2EAE2F0000000A /* RideConnectShareExtension */,\n\t\t\t);")

# Add build configs
content = content.replace("/* Begin XCBuildConfiguration section */", "/* Begin XCBuildConfiguration section */\n" + build_config)

with open(project_path, "w") as f:
    f.write(content)

print("Successfully updated project.pbxproj with RideConnectShareExtension!")
