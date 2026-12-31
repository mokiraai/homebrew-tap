# frozen_string_literal: true

require_relative "stage"
require "cask/installer"

def should_reject(message)
  yield
  raise "accepted #{message}"
rescue ArgumentError => error
  raise unless error.message.include?(message)
end

# Mock only the macOS verification utilities. Exercise actual rendering,
# metadata parsing, package version checks and output handling.
class FixtureRelease < Release
  attr_accessor :broken_network, :wrong_release

  def run(*cmd)
    case cmd[1]
    when "--check-signature"
      "  1. Developer ID Installer: Fixture (P582J992UM)"
    when "--assess"
      ""
    when "--expand"
      components = COMPONENTS.merge(@clients)
      choices = components.map do |choice, id|
        version = @clients.empty? || @clients.key?(choice) ? @version : "1.5.0"
        version = "1.4.0" if wrong_release && choice == "network"
        dir = File.join(cmd.last, "#{choice}.pkg")
        FileUtils.mkdir_p(dir)
        File.write(File.join(dir, "PackageInfo"), %(<pkg-info identifier="#{id}" version="#{version}"/>))
        %(<choice id="#{choice}"><pkg-ref id="#{id}"/></choice>)
      end
      File.write(File.join(cmd.last, "Distribution"), "<installer-gui-script>#{choices.join}</installer-gui-script>")
    when "-showChoicesAfterApplyingChangesXML"
      selected = COMPONENTS.keys + @clients.keys
      selected.delete("network") if broken_network
      Plist.parse_xml(File.read(cmd[2])).each { |change| selected.delete(change.fetch("choiceIdentifier")) }
      Plist::Emit.dump(selected.map do |id|
        { "choiceAttribute" => "selected", "choiceIdentifier" => id, "attributeSetting" => 1 }
      end)
    else
      raise "unexpected command #{cmd}"
    end
  end
end

# Exercise Homebrew's actual loader offline. No package is installed.
digest = Digest::SHA256.hexdigest("fixture only")
version = "1.23.4"
mesh = "mokiraai/tap/mokira-mesh"
%w[mokira-mesh mokira-desktop code].each do |token|
  product = token.delete_prefix("mokira-")
  file = "Mokira-#{product.capitalize}.pkg"
  url = "https://updates.mokira.ai/#{product}/releases/#{version}/#{file}"
  release = FixtureRelease.new(token, version, url, digest)
  source = if token == "code"
    <<~CASK
      cask "code" do
        version "#{version}"
        sha256 "#{digest}"
        url "#{url}"
        depends_on cask: "#{mesh}"
        pkg "#{file}", choices: [
          { "choiceIdentifier" => "code", "choiceAttribute" => "selected", "attributeSetting" => 0 },
          { "choiceIdentifier" => "code-path", "choiceAttribute" => "selected", "attributeSetting" => 0 },
        ]
        binary "expanded/code-component.pkg/Payload/bin/mokira"
        uninstall script: { executable: "/usr/bin/true", sudo: false }
      end
    CASK
  else
    release.render
  end
  cask = release.validate(source)
  raise "unexpected dependency" unless cask.depends_on.cask == (product == "mesh" ? [] : [mesh])
  raise "missing package on stale dependency" unless cask.artifacts.grep(Cask::Artifact::Pkg).one?
  if product != "mesh"
    # Inject a dependency object instead of touching the user's Brew receipts.
    # Ask Brew itself which dependencies would be installed in each state.
    dependency = Cask::CaskLoader.from_content('cask "mokira-mesh" do
      version "1.0.0"
    end')
    installer = Cask::Installer.new(cask)
    installer.define_singleton_method(:cask_and_formula_dependencies) { [dependency] }
    [false, true].each do |installed|
      dependency.define_singleton_method(:installed?) { installed }
      missing = installer.send(:missing_cask_and_formula_dependencies)
      raise "unexpected dependency resolution" unless missing == (installed ? [] : [dependency])
    end
    should_reject("dependency") { release.validate(source.gsub(mesh, "other/tap/mesh")) }
  end
  should_reject("receipt") { release.validate(source.sub(/^  uninstall .+$/, '  uninstall pkgutil: "ai.mokira.amesh"')) }
  should_reject("metadata") { release.validate(source.sub(digest, "1" * 64)) }
  should_reject("URL") { Release.new(token, version, url.sub(version, "latest"), digest) }
  should_reject("URL") { Release.new(token, version, url.sub("updates.", "external."), digest) }
  should_reject("digest") { Release.new(token, version, url, "abc") }
  should_reject("version") { Release.new(token, '1.0.0" + system("false")', url, digest) }
  if token == "code"
    should_reject("binary link") { release.validate(source.sub("Payload/bin/mokira", "Payload/bin/other")) }
    should_reject("choices") { release.validate(source.sub("code-path", "path")) }
  end
  Dir.mktmpdir do |dir|
    pkg = File.join(dir, file)
    code_digest = Digest::SHA256.hexdigest(source)
    if token == "code"
      File.write(File.join(dir, "code.rb"), source)
      should_reject("Code cask digest") { release.stage(pkg, dir, digest) }
    end
    File.write(pkg, "corrupt")
    should_reject("package digest") { release.stage(pkg, dir, code_digest) }
    File.write(pkg, "fixture only")
    release.wrong_release = true
    should_reject("mismatched component") { release.stage(pkg, dir, code_digest) }
    release.wrong_release = false
    release.broken_network = true
    should_reject("Installer choices") { release.stage(pkg, dir, code_digest) }
    raise "staged broken package" if File.exist?(File.join(dir, "Casks"))
    release.broken_network = false
    release.stage(pkg, dir, code_digest)
    release.validate(File.read(File.join(dir, "Casks", token[0], "#{token}.rb")))
  end
  puts "#{token}: cask metadata, dependency, installer and removal checks passed"
end
