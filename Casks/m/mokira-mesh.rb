cask "mokira-mesh" do
  version "1.7.1"
  sha256 "6b652ec77cde22c77ec4015dd750f99f82e2959070f0d3ee04011bb9d52bdb96"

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
