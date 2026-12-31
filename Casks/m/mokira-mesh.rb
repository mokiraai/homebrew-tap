cask "mokira-mesh" do
  version "1.6.0"
  sha256 "dd4e4ec1b2098a550d7597f97ffa665f745b777f2f9e1c07f4738b6cff37bcfb"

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
