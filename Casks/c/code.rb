cask "code" do
  version "4.7.0"
  sha256 "e434549d17128a98effa0416d0e0cb363585755afcedb0e0dc13f21b4d1f908f"

  url "https://updates.mokira.ai/code/releases/#{version}/Mokira-Code.pkg"
  name "Mokira Code"
  desc "AI coding agent for the terminal with shared Amesh networking"
  homepage "https://mokira.ai/"

  depends_on cask: "mokiraai/tap/mokira-mesh"
  depends_on arch: :arm64
  depends_on macos: :sequoia

  # The CLI includes a connector with a stricter minimum than Sequoia.
  if (os_version && os_version < "15.5") || caskroom_path.to_s != "/opt/homebrew/Caskroom/code"
    disable! date: "2026-12-30", because: "requires macOS 15.5 or later and Apple Silicon Homebrew in /opt/homebrew"
  end

  preflight_steps do
    run "/usr/sbin/spctl", args: ["--assess", "--type", "install", "{{staged_path}}/Mokira-Code.pkg"]
    # Homebrew replays preflight against the restored stage on rollback.
    unless_path_exists "expanded" do
      run "/usr/sbin/pkgutil", args: ["--expand-full", "{{staged_path}}/Mokira-Code.pkg", "{{staged_path}}/expanded"]
    end
    run "/usr/bin/codesign",
        args: ["--verify", "--strict", '-R=anchor apple generic and certificate leaf[subject.OU] = "P582J992UM" and identifier "ai.mokira.code.cli"',
               "{{staged_path}}/expanded/code-component.pkg/Payload/bin/mokira"]
    run "/bin/echo", args: ["Updating shared Mesh services may briefly interrupt local models."], print_stdout: true
  end

  pkg "Mokira-Code.pkg", choices: [
    { "choiceIdentifier" => "code", "choiceAttribute" => "selected", "attributeSetting" => 0 },
    { "choiceIdentifier" => "code-path", "choiceAttribute" => "selected", "attributeSetting" => 0 },
  ]
  binary "expanded/code-component.pkg/Payload/bin/mokira"
  uninstall script: { executable: "/usr/bin/true", sudo: false }

  caveats <<~EOS
    Requires macOS 15.5 or later.
    Run mokira, or join your team's mesh with mokira join '<invite>'.
    Mesh setup runs during installation.
    Removing Code retains Amesh services, enrollment, models and your data.
  EOS
end
