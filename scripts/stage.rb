# frozen_string_literal: true

# Run with brew ruby on the builder against already qualified macOS release outputs.
require "cask/cask_loader"
require "digest"
require "fileutils"
require "open3"
require "plist"
require "rexml/document"
require "tmpdir"

class Release
  MESH = "mokiraai/tap/mokira-mesh"
  MESH_ID = "ai.mokira.amesh.standalone"
  COMPONENTS = { "core" => MESH_ID, "network" => "#{MESH_ID}.network", "path" => "#{MESH_ID}.path" }.freeze
  CLIENTS = {
    "mokira-mesh" => {},
    "mokira-desktop" => { "desktop" => "ai.mokira.desktop.app" },
    "code" => { "code" => "ai.mokira.code", "code-path" => "ai.mokira.code.path" },
  }.freeze
  DESKTOP_RECEIPT = '^ai\.mokira\.desktop\.app$'
  KEEP_MESH = { executable: "/usr/bin/true", sudo: false }.freeze

  def initialize(token, version, url, digest)
    @clients = CLIENTS.fetch(token)
    @token, @version, @url, @digest = token, version, url, digest
    @product = token.delete_prefix("mokira-")
    @file = "Mokira-#{@product.capitalize}.pkg"
    raise ArgumentError, "invalid version" unless version.match?(/\A(?:0|[1-9]\d{0,8})(?:\.(?:0|[1-9]\d{0,8})){2}\z/)
    raise ArgumentError, "invalid digest" unless digest.match?(/\A[a-f0-9]{64}\z/)
    unless url == "https://updates.mokira.ai/#{@product}/releases/#{version}/#{@file}"
      raise ArgumentError, "expected the immutable release URL"
    end
  end

  def render
    raise ArgumentError, "use the Code producer's signed release inputs" if @token == "code"

    desktop = @token == "mokira-desktop"
    description = desktop ? "Desktop client for Mokira agents and models" : "Shared model and networking services for Mokira"
    uninstall = desktop ? "pkgutil: #{DESKTOP_RECEIPT.inspect}" : 'script: { executable: "/usr/bin/true", sudo: false }'
    <<~CASK.gsub(/^ +$\n/, "")
      cask "#{@token}" do
        version "#{@version}"
        sha256 "#{@digest}"

        url "#{@url.sub("/#{@version}/", '/#{version}/')}"
        name "Mokira #{@product.capitalize}"
        desc "#{description}"
        homepage "https://mokira.ai/"

        depends_on arch: :arm64
        depends_on macos: :sonoma
        #{%(depends_on cask: "#{MESH}") if desktop}

        preflight_steps do
          run "/bin/echo", args: ["Updating shared Mesh services may briefly interrupt local models."], print_stdout: true
          run "/usr/sbin/spctl", args: ["--assess", "--type", "install", "{{staged_path}}/#{@file}"]
        end

        pkg "#{@file}"

        # Direct installations can still need Mesh after Homebrew removes this cask.
        uninstall #{uninstall}

        caveats <<~EOS
          Removing this cask retains shared Mesh services, enrollment, models and settings.
        EOS
      end
    CASK
  end

  def validate(source)
    cask = Cask::CaskLoader.from_content(source)
    unless [cask.token, cask.version.to_s, cask.url.to_s, cask.sha256.to_s] == [@token, @version, @url, @digest]
      raise ArgumentError, "incorrect release metadata"
    end
    expected = @clients.empty? ? [] : [MESH]
    raise ArgumentError, "incorrect Mesh dependency" unless cask.depends_on.cask == expected

    # Brew skips dependencies that are already installed. Execute the combined
    # package even in that case, letting the signed installer decide on reuse.
    pkgs = cask.artifacts.grep(Cask::Artifact::Pkg)
    raise ArgumentError, "missing installer" unless pkgs.one? && pkgs.first.summarize == @file
    choices = pkgs.first.stanza_options.fetch(:choices, [])
    disabled = @token == "code" ? @clients.keys : []
    wanted = disabled.map do |id|
      { "choiceIdentifier" => id, "choiceAttribute" => "selected", "attributeSetting" => 0 }
    end
    raise ArgumentError, "incorrect package choices" unless choices == wanted

    bins = cask.artifacts.grep(Cask::Artifact::Binary).map(&:summarize)
    expected_bins = @token == "code" ? ["expanded/code-component.pkg/Payload/bin/mokira"] : []
    raise ArgumentError, "incorrect binary link" unless bins == expected_bins

    removal = cask.artifacts.grep(Cask::Artifact::AbstractUninstall).map(&:directives)
    allowed = @token == "mokira-desktop" ? { pkgutil: DESKTOP_RECEIPT } : { script: KEEP_MESH }
    raise ArgumentError, "unsafe receipt removal" unless removal == [allowed.merge(signal: [])]
    cask
  end

  def run(*cmd)
    stdout, stderr, status = Open3.capture3({ "LC_ALL" => "C" }, *cmd)
    raise "#{cmd.first} failed: #{stderr}" unless status.success?
    stdout
  end

  def check_package(pkg, changes)
    raise ArgumentError, "package digest mismatch" unless Digest::SHA256.file(pkg).hexdigest == @digest
    signature = run("/usr/sbin/pkgutil", "--check-signature", pkg)
    raise "unexpected Installer signer" unless signature.match?(/^\s*1\. Developer ID Installer: .+ \(P582J992UM\)\s*$/)
    run("/usr/sbin/spctl", "--assess", "--type", "install", pkg)

    Dir.mktmpdir do |dir|
      root = File.join(dir, "expanded")
      run("/usr/sbin/pkgutil", "--expand", pkg, root)
      check_components(root)
      changes_path = File.join(dir, "choices.xml")
      File.write(changes_path, Plist::Emit.dump(changes))
      xml = run("/usr/sbin/installer", "-showChoicesAfterApplyingChangesXML", changes_path, "-pkg", pkg, "-target", "/")
      check_choices(Plist.parse_xml(xml))
    end
  end

  def check_components(root)
    dist = REXML::Document.new(File.read(File.join(root, "Distribution")))
    versions = Dir.glob(File.join(root, "*/PackageInfo")).to_h do |file|
      info = REXML::Document.new(File.read(file)).root
      [info.attributes["identifier"], info.attributes["version"]]
    end
    shared_version = @clients.empty? ? @version : versions.fetch(MESH_ID)
    COMPONENTS.merge(@clients).each do |choice, id|
      ref = dist.elements["*/choice[@id='#{choice}']/pkg-ref"]
      expected = @clients.key?(choice) ? @version : shared_version
      unless ref && ref.attributes["id"] == id && expected && versions[id] == expected
        raise ArgumentError, "missing or mismatched component #{id}"
      end
    end
  end

  def check_choices(rows)
    selected = rows.select { |row| row.fetch("choiceAttribute") == "selected" && row.fetch("attributeSetting") == 1 }
    expected = COMPONENTS.keys + (@token == "code" ? [] : @clients.keys)
    unless selected.map { |row| row.fetch("choiceIdentifier") }.sort == expected.sort
      raise ArgumentError, "Installer choices exclude shared services or install unexpected components"
    end
  end

  def stage(pkg, output, code_digest)
    source = if @token == "code"
      # Homebrew evaluates casks as Ruby. Pin the producer output before parsing.
      text = File.read(File.join(File.dirname(pkg), "code.rb"))
      raise ArgumentError, "Code cask digest mismatch" unless Digest::SHA256.hexdigest(text) == code_digest
      text
    else
      render
    end
    cask = validate(source)
    check_package(pkg, cask.artifacts.grep(Cask::Artifact::Pkg).first.stanza_options.fetch(:choices, []))
    path = File.join(output, "Casks", @token[0], "#{@token}.rb")
    FileUtils.mkdir_p(File.dirname(path))
    File.open(path, "wx") { |file| file.write(source) }
    puts path
  end
end

if $PROGRAM_NAME == __FILE__
  unless ARGV.length == (ARGV.first == "code" ? 7 : 6)
    abort "usage: brew ruby scripts/stage.rb -- TOKEN VERSION URL SHA256 PKG OUTPUT_DIR [CODE_RB_SHA256]"
  end
  Release.new(*ARGV.take(4)).stage(*ARGV.values_at(4, 5, 6))
end
