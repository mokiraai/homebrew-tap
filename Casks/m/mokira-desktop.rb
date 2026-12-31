cask "mokira-desktop" do
  version "0.14.0"
  sha256 "e564fb817c2beafe4836f2ef7e2c06a45e3a8f3a973aee07e51b82cbaf84a798"

  url "https://updates.mokira.ai/desktop/releases/#{version}/Mokira-Desktop.pkg"
  name "Mokira Desktop"
  desc "Desktop client for Mokira agents and models"
  homepage "https://mokira.ai/"

  depends_on arch: :arm64
  depends_on macos: :sonoma
  depends_on cask: "mokiraai/tap/mokira-mesh"

  preflight_steps do
    run "/bin/echo", args: ["Updating shared Mesh services may briefly interrupt local models."], print_stdout: true
    run "/usr/sbin/spctl", args: ["--assess", "--type", "install", "{{staged_path}}/Mokira-Desktop.pkg"]
  end

  pkg "Mokira-Desktop.pkg"

  # Direct installations can still need Mesh after Homebrew removes this cask.
  uninstall pkgutil: "^ai\\.mokira\\.desktop\\.app$"

  caveats <<~EOS
    Removing this cask retains shared Mesh services, enrollment, models and settings.
  EOS
end
