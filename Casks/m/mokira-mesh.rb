cask "mokira-mesh" do
  version "1.8.0"
  sha256 "a0530ff9e512b3413b6256cf09a18ec8a6800454859e67feed5bb7f4dadba1d4"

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
