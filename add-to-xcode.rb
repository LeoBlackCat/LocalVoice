#!/usr/bin/env ruby
require 'xcodeproj'

# Open the project
project_path = 'tts.xcodeproj'
project = Xcodeproj::Project.open(project_path)

# Get the target
target = project.targets.first

# Get the main group
main_group = project.main_group['tts']

# Add Objective-C files if not already added
['EspeakWrapper.h', 'EspeakWrapper.m', 'tts-Bridging-Header.h'].each do |filename|
  file_path = "tts/#{filename}"
  unless main_group.files.find { |f| f.path == filename }
    file_ref = main_group.new_reference(file_path)
    if filename.end_with?('.m')
      target.source_build_phase.add_file_reference(file_ref)
    elsif filename.end_with?('.h') && !filename.include?('Bridging')
      target.headers_build_phase.add_file_reference(file_ref)
    end
    puts "Added: #{filename}"
  end
end

# Add Phonemizer.swift if not already added
unless main_group.files.find { |f| f.path == 'Phonemizer.swift' }
  file_ref = main_group.new_reference('tts/Phonemizer.swift')
  target.source_build_phase.add_file_reference(file_ref)
  puts "Added: Phonemizer.swift"
end

# Add framework
frameworks_group = project.main_group.find_subpath('Frameworks') || project.main_group.new_group('Frameworks')
framework_path = 'espeak-ng.xcframework'
unless frameworks_group.files.find { |f| f.path == framework_path }
  framework_ref = frameworks_group.new_reference(framework_path)
  target.frameworks_build_phase.add_file_reference(framework_ref)
  puts "Added: espeak-ng.xcframework"
end

# Add bundle
resources_path = 'EspeakResources.bundle'
unless main_group.files.find { |f| f.path == resources_path }
  bundle_ref = main_group.new_reference(resources_path)
  target.resources_build_phase.add_file_reference(bundle_ref)
  puts "Added: EspeakResources.bundle"
end

# Set bridging header
target.build_configurations.each do |config|
  config.build_settings['SWIFT_OBJC_BRIDGING_HEADER'] = 'LocalAI/tts-Bridging-Header.h'
  puts "Set bridging header in #{config.name}"
end

# Save the project
project.save

puts "\n✅ Project updated successfully!"
puts "Now run: xcodebuild -scheme tts -sdk iphoneos"
