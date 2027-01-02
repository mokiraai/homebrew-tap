cask "code" do
  version "4.11.0"
  sha256 "9841b2bf47050bacbbde105db2505dc15ced7ca92fc9deb19b7e8687d4c1a30c"

  url "https://updates.mokira.ai/code/releases/#{version}/Mokira-Code.pkg"
  name "Mokira Code"
  desc "AI coding agent for the terminal with shared Mokira Mesh"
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
    run "/bin/echo", args: ["Code and Desktop share Mokira Mesh. macOS needs administrator approval for its background model and network services. Updates may briefly interrupt local models in both apps."], print_stdout: true
  end

  pkg "Mokira-Code.pkg", choices: [
    { "choiceIdentifier" => "code", "choiceAttribute" => "selected", "attributeSetting" => 0 },
    { "choiceIdentifier" => "code-path", "choiceAttribute" => "selected", "attributeSetting" => 0 },
  ]
  binary "expanded/code-component.pkg/Payload/bin/mokira"
  uninstall script: { executable: "/usr/bin/true", sudo: false }

  caveats <<~EOS
    Requires macOS 15.5 or later.
    Press Command-Space, type Terminal and press Return.
    Type cd followed by a space, drag your project folder from Finder
    into Terminal and press Return. Then type mokira and press Return.
    Try asking Code "Explain this project in three sentences."
    Check where your question and project context will go before sending.

    If you see "command not found", try /opt/homebrew/bin/mokira
    in the same folder. Removing Code keeps Mesh, memberships, models
    and your data.
  EOS
end
