cask "mokira-mesh" do
  version "1.7.0"
  sha256 "a7fb9c2a8036e7a826f72b4580288c035a7ff52930b1680d72574aace007fe0c"

  url "https://updates.mokira.ai/mesh/releases/#{version}/Mokira-Mesh.pkg"
  name "Mokira Mesh"
  desc "Shared model and networking services for Mokira"
  homepage "https://mokira.ai/"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  preflight_steps do
    run "/bin/echo", args: ["Updating shared Mesh services may briefly interrupt local models."], print_stdout: true
    run "/usr/sbin/spctl", args: ["--assess", "--type", "install", "{{staged_path}}/Mokira-Mesh.pkg"]
  end

  pkg "Mokira-Mesh.pkg"

  # Direct installations can still need Mesh after Homebrew removes this cask.
  uninstall script: { executable: "/usr/bin/true", sudo: false }

  caveats <<~EOS
    Removing this cask retains shared Mesh services, enrollment, models and settings.
  EOS
end
