# Adds the Apple Watch app («دفتر الحسابات» on the wrist) to the generated iOS project.
require 'xcodeproj'
require 'fileutils'

team = ENV['APPLE_TEAM_ID'].to_s
name = ENV['BUILD_NAME'] || '1.0.0'
num = ENV['BUILD_NUM'] || '1'
proj = Xcodeproj::Project.open('ios/Runner.xcodeproj')
app = proj.targets.find { |t| t.name == 'Runner' }
raise 'no Runner target' unless app

FileUtils.mkdir_p('ios/LedgerWatch')
FileUtils.cp('tool/ios_watch/LedgerWatchApp.swift', 'ios/LedgerWatch/')

wa = proj.new_target(:application, 'LedgerWatch', :watchos, '10.0')
g = proj.main_group.new_group('LedgerWatch', 'LedgerWatch')
wa.add_file_references([g.new_file('LedgerWatchApp.swift')])
wa.build_configurations.each do |c|
  s = c.build_settings
  s['DEVELOPMENT_TEAM'] = team unless team.empty?
  s['CODE_SIGN_STYLE'] = 'Manual'
  s['MARKETING_VERSION'] = name
  s['CURRENT_PROJECT_VERSION'] = num
  s['SWIFT_VERSION'] = '5.0'
  s['SKIP_INSTALL'] = 'YES'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.abualathari.smartLedger.watchkitapp'
  s['PRODUCT_NAME'] = 'LedgerWatch'
  s['SDKROOT'] = 'watchos'
  s['SUPPORTED_PLATFORMS'] = 'watchos watchsimulator'
  s['ALLOW_TARGET_PLATFORM_SPECIALIZATION'] = 'NO'
  s.delete('IPHONEOS_DEPLOYMENT_TARGET')
  s['WATCHOS_DEPLOYMENT_TARGET'] = '10.0'
  s['TARGETED_DEVICE_FAMILY'] = '4'
  s['GENERATE_INFOPLIST_FILE'] = 'YES'
  s['INFOPLIST_KEY_CFBundleDisplayName'] = 'دفتر الحسابات'
  s['INFOPLIST_KEY_WKCompanionAppBundleIdentifier'] = 'com.abualathari.smartLedger'
  s['INFOPLIST_KEY_WKRunsIndependentlyOfCompanionApp'] = 'NO'
  s['INFOPLIST_KEY_UISupportedInterfaceOrientations'] = 'UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown'
  s['INFOPLIST_KEY_CFBundleDevelopmentRegion'] = 'ar'
  s['ASSETCATALOG_COMPILER_APPICON_NAME'] = 'AppIcon'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks']
  if ENV['WATCH_PROFILE'].to_s != ''
    s['PROVISIONING_PROFILE_SPECIFIER'] = ENV['WATCH_PROFILE']
    s['CODE_SIGN_IDENTITY'] = 'Apple Distribution'
  end
end

# the watch's icon, from the app's own
assets = 'ios/LedgerWatch/Assets.xcassets'
FileUtils.mkdir_p("#{assets}/AppIcon.appiconset")
File.write("#{assets}/Contents.json", '{"info":{"author":"xcode","version":1}}')
File.write("#{assets}/AppIcon.appiconset/Contents.json",
           '{"images":[{"filename":"icon.png","idiom":"universal","platform":"watchos","size":"1024x1024"}],"info":{"author":"xcode","version":1}}')
src = 'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png'
system('sips', '-s', 'format', 'png', '-z', '1024', '1024', src, '--out', "#{assets}/AppIcon.appiconset/icon.png") || raise('watch icon not made')
wa.add_resources([g.new_file('Assets.xcassets')])

app.add_dependency(wa)
ph = app.new_copy_files_build_phase('Embed Watch Content')
ph.dst_subfolder_spec = '16'
ph.dst_path = '$(CONTENTS_FOLDER_PATH)/Watch'
bf = ph.add_file_reference(wa.product_reference, true)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
# before the Flutter scripts that strip and sign
app.build_phases.delete(ph)
i = app.build_phases.index { |p| p.respond_to?(:name) && p.name.to_s.include?('Thin Binary') } || app.build_phases.length
app.build_phases.insert(i, ph)

# ---------------- the home-screen and lock-screen widgets ----------------
FileUtils.mkdir_p('ios/LedgerWidgets')
%w[LedgerWidgets.swift Info.plist Widgets.entitlements].each { |f| FileUtils.cp("tool/ios_widgets/#{f}", 'ios/LedgerWidgets/') }
w = proj.new_target(:app_extension, 'LedgerWidgets', :ios, '16.0')
wg = proj.main_group.new_group('LedgerWidgets', 'LedgerWidgets')
w.add_file_references([wg.new_file('LedgerWidgets.swift')])
wg.new_file('Info.plist')
wg.new_file('Widgets.entitlements')
w.add_system_framework('WidgetKit')
w.add_system_framework('SwiftUI')
w.build_configurations.each do |c|
  s = c.build_settings
  s['DEVELOPMENT_TEAM'] = team unless team.empty?
  s['CODE_SIGN_STYLE'] = 'Manual'
  s['MARKETING_VERSION'] = name
  s['CURRENT_PROJECT_VERSION'] = num
  s['SWIFT_VERSION'] = '5.0'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['SKIP_INSTALL'] = 'YES'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.abualathari.smartLedger.Widgets'
  s['INFOPLIST_FILE'] = 'LedgerWidgets/Info.plist'
  s['CODE_SIGN_ENTITLEMENTS'] = 'LedgerWidgets/Widgets.entitlements'
  s['PRODUCT_NAME'] = 'LedgerWidgets'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '16.0'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  if ENV['WIDGET_PROFILE'].to_s != ''
    s['PROVISIONING_PROFILE_SPECIFIER'] = ENV['WIDGET_PROFILE']
    s['CODE_SIGN_IDENTITY'] = 'Apple Distribution'
  end
end
app.add_dependency(w)
ex = app.new_copy_files_build_phase('Embed App Extensions')
ex.dst_subfolder_spec = '13'
xf = ex.add_file_reference(w.product_reference, true)
xf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
app.build_phases.delete(ex)
j = app.build_phases.index { |p| p.respond_to?(:name) && p.name.to_s.include?('Thin Binary') } || app.build_phases.length
app.build_phases.insert(j, ex)

proj.save
puts 'added LedgerWatch and LedgerWidgets'
