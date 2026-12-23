#!/usr/bin/env ruby
# frozen_string_literal: true

require 'xcodeproj'
require 'pathname'

ROOT = Pathname.new(__dir__).parent.realpath
PROJECT_PATH = ROOT.join('ClubPoker.xcodeproj')

project = Xcodeproj::Project.new(PROJECT_PATH.to_s)
project.root_object.attributes['LastSwiftUpdateCheck'] = '2600'
project.root_object.attributes['LastUpgradeCheck'] = '2600'

# Ensure deterministic build settings at project level
project.build_configurations.each do |config|
  s = config.build_settings
  s['ALWAYS_SEARCH_USER_PATHS'] = 'NO'
  s['CLANG_ENABLE_MODULES'] = 'YES'
  s['CLANG_ENABLE_OBJC_ARC'] = 'YES'
  s['ENABLE_STRICT_OBJC_MSGSEND'] = 'YES'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  s['SDKROOT'] = 'iphoneos'
  s['SUPPORTED_PLATFORMS'] = 'iphoneos iphonesimulator'
  s['SUPPORTS_MACCATALYST'] = 'NO'
  s['SWIFT_VERSION'] = '5.0'
  s['SWIFT_STRICT_CONCURRENCY'] = 'targeted'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  if config.name == 'Debug'
    s['ENABLE_TESTABILITY'] = 'YES'
    s['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG'
    s['SWIFT_OPTIMIZATION_LEVEL'] = '-Onone'
    s['ENTITLEMENTS_ALLOWED[sdk=iphonesimulator*]'] = 'YES'
  else
    s['SWIFT_OPTIMIZATION_LEVEL'] = '-O'
  end
end

# Helper to recursively add files into groups sorted deterministically
def add_files_to_group(group, dir_path, target, resource_extensions: ['.xcassets', '.png', '.wav', '.xcprivacy'])
  return unless dir_path.exist?

  dir_path.children.sort_by(&:to_s).each do |child|
    name = child.basename.to_s
    next if name.start_with?('.')

    if child.directory?
      if resource_extensions.any? { |ext| name.end_with?(ext) }
        ref = group.new_reference(child.to_s)
        target.resources_build_phase.add_file_reference(ref, true)
      else
        subgroup = group.find_subpath(name, true)
        subgroup.set_source_tree('<group>')
        subgroup.set_path(name)
        add_files_to_group(subgroup, child, target, resource_extensions: resource_extensions)
      end
    elsif child.file?
      if name.end_with?('.swift')
        ref = group.new_file(child.to_s)
        target.source_build_phase.add_file_reference(ref, true)
      elsif name == 'Info.plist' || name.end_with?('.storekit') || name.end_with?('.entitlements')
        group.new_file(child.to_s)
      elsif resource_extensions.any? { |ext| name.end_with?(ext) }
        ref = group.new_file(child.to_s)
        target.resources_build_phase.add_file_reference(ref, true)
      end
    end
  end
end

# 1. Targets
core_target = project.new_target(:framework, 'ClubPokerCore', :ios, '17.0')
app_target = project.new_target(:application, 'ClubPoker', :ios, '17.0')
tests_target = project.new_target(:unit_test_bundle, 'ClubPokerTests', :ios, '17.0')

# Clear default files/groups if any
sources_group = project.main_group.new_group('Sources', 'Sources')
core_group = sources_group.new_group('ClubPokerCore', 'ClubPokerCore')
app_group = sources_group.new_group('ClubPokerApp', 'ClubPokerApp')
tests_group = project.main_group.new_group('Tests', 'Tests')
unit_tests_group = tests_group.new_group('ClubPokerTests', 'ClubPokerTests')

# Populate source files
add_files_to_group(core_group, ROOT.join('Sources/ClubPokerCore'), core_target)
add_files_to_group(app_group, ROOT.join('Sources/ClubPokerApp'), app_target)
add_files_to_group(unit_tests_group, ROOT.join('Tests/ClubPokerTests'), tests_target)

app_swift_files = Dir.glob(ROOT.join('Sources/ClubPokerApp/**/*.swift').to_s)
has_app_sources = !app_swift_files.empty?

# 2. Build Settings per target
core_target.build_configurations.each do |config|
  s = config.build_settings
  s['PRODUCT_NAME'] = 'ClubPokerCore'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.shekhardokania.clubpoker.core'
  s['MARKETING_VERSION'] = '1.0'
  s['CURRENT_PROJECT_VERSION'] = '24'
  s['DEFINES_MODULE'] = 'YES'
  s['SKIP_INSTALL'] = 'YES'
  s['GENERATE_INFOPLIST_FILE'] = 'YES'
  s['DYLIB_INSTALL_NAME_BASE'] = '@rpath'
  s['LD_RUNPATH_SEARCH_PATHS'] = '$(inherited) @executable_path/Frameworks @loader_path/Frameworks'
  s['SWIFT_VERSION'] = '5.0'
  s['SWIFT_STRICT_CONCURRENCY'] = 'targeted'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['DEVELOPMENT_TEAM'] = 'RNUYCRA6B6'
  s['ENABLE_TESTING_SEARCH_PATHS'] = 'YES'
end

app_target.build_configurations.each do |config|
  s = config.build_settings
  s['PRODUCT_NAME'] = 'ClubPoker'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.shekhardokania.clubpoker'
  s['MARKETING_VERSION'] = '1.0'
  s['CURRENT_PROJECT_VERSION'] = '24'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['INFOPLIST_FILE'] = 'Sources/ClubPokerApp/Info.plist'
  s['CODE_SIGN_ENTITLEMENTS'] = 'Sources/ClubPokerApp/ClubPoker.entitlements'
  s['ASSETCATALOG_COMPILER_APPICON_NAME'] = 'AppIcon'
  s['LD_RUNPATH_SEARCH_PATHS'] = '$(inherited) @executable_path/Frameworks @loader_path/Frameworks'
  s['SWIFT_VERSION'] = '5.0'
  s['SWIFT_STRICT_CONCURRENCY'] = 'targeted'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['DEVELOPMENT_TEAM'] = 'RNUYCRA6B6'
end

tests_target.build_configurations.each do |config|
  s = config.build_settings
  s['PRODUCT_NAME'] = 'ClubPokerTests'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.shekhardokania.clubpoker.tests'
  s['MARKETING_VERSION'] = '1.0'
  s['CURRENT_PROJECT_VERSION'] = '24'
  s['GENERATE_INFOPLIST_FILE'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = '$(inherited) @executable_path/Frameworks @loader_path/Frameworks'
  s['SWIFT_VERSION'] = '5.0'
  s['SWIFT_STRICT_CONCURRENCY'] = 'targeted'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['DEVELOPMENT_TEAM'] = 'RNUYCRA6B6'
  s['ENABLE_TESTING_SEARCH_PATHS'] = 'YES'
  if has_app_sources
    s['TEST_HOST'] = '$(BUILT_PRODUCTS_DIR)/ClubPoker.app/ClubPoker'
    s['BUNDLE_LOADER'] = '$(TEST_HOST)'
  else
    s.delete('TEST_HOST')
    s.delete('BUNDLE_LOADER')
  end
end

# 3. Dependencies & Linking
# ClubPoker app depends on, links, and embeds ClubPokerCore.framework ONLY in ClubPoker
app_target.add_dependency(core_target)
app_target.frameworks_build_phase.add_file_reference(core_target.product_reference, true)

embed_phase = app_target.new_copy_files_build_phase('Embed Frameworks')
embed_phase.dst_subfolder_spec = '10' # Frameworks
embed_file = embed_phase.add_file_reference(core_target.product_reference, true)
embed_file.settings = { 'ATTRIBUTES' => ['CodeSignOnCopy', 'RemoveHeadersOnCopy'] }

# ClubPokerTests links ClubPokerCore.framework without embedding it
tests_target.add_dependency(core_target)
tests_target.add_dependency(app_target) if has_app_sources
tests_target.frameworks_build_phase.add_file_reference(core_target.product_reference, true)

# 3b. Swift Package Dependencies (sentry-cocoa)
sentry_pkg = project.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference)
sentry_pkg.repositoryURL = 'https://github.com/getsentry/sentry-cocoa.git'
sentry_pkg.requirement = {
  'kind' => 'upToNextMajorVersion',
  'minimumVersion' => '8.40.0',
}
project.root_object.package_references << sentry_pkg

[core_target, app_target].each do |target|
  sentry_dep = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  sentry_dep.package = sentry_pkg
  sentry_dep.product_name = 'Sentry'
  target.package_product_dependencies << sentry_dep

  sentry_build_file = project.new(Xcodeproj::Project::Object::PBXBuildFile)
  sentry_build_file.product_ref = sentry_dep
  target.frameworks_build_phase.files << sentry_build_file
end

# 4. Shared Schemes
schemes_dir = PROJECT_PATH.join('xcshareddata/xcschemes')
schemes_dir.mkpath

core_scheme = Xcodeproj::XCScheme.new
core_scheme.add_build_target(core_target)
core_scheme.add_test_target(tests_target)
core_scheme.set_launch_target(core_target)
core_scheme.save_as(PROJECT_PATH.to_s, 'ClubPokerCore', true)

app_scheme = Xcodeproj::XCScheme.new
app_scheme.add_build_target(app_target)
app_scheme.add_test_target(tests_target)
app_scheme.set_launch_target(app_target)

# ClubPoker.storekit is loaded explicitly by SKTestSession in StoreKitBillingServiceTests;
# do not attach StoreKitConfigurationFileReference to LaunchAction so device/Xcode runs hit real App Store Sandbox.
app_scheme.launch_action.xml_element.delete_element('StoreKitConfigurationFileReference')

app_scheme.save_as(PROJECT_PATH.to_s, 'ClubPoker', true)

project.save

debug_entitlements_path = PROJECT_PATH.join('ClubPokerDebug.entitlements')
debug_entitlements_path.write(<<~PLIST)
  <?xml version="1.0" encoding="UTF-8"?>
  <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
  <plist version="1.0">
  <dict>
      <key>com.apple.developer.applesignin</key>
      <array>
          <string>Default</string>
      </array>
      <key>get-task-allow</key>
      <true/>
  </dict>
  </plist>
PLIST

puts "Generated #{PROJECT_PATH} (has_app_sources=#{has_app_sources})"
