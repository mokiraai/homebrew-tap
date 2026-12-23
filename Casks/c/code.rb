cask "code" do
  version "2.3.0"
  sha256 "6b326d944de57303a779c327a8f96dad8429eb6aa3417dd319c7276f8842c925"

  url "https://updates.mokira.ai/code/releases/#{version}/Mokira-Code.pkg"
  name "Mokira Code"
  desc "AI coding agent for the terminal with shared Amesh networking"
  homepage "https://mokira.ai/"

  depends_on arch: :arm64
  depends_on macos: :sequoia

  pkg "Mokira-Code.pkg"
  binary "/Library/Application Support/Mokira Code/bin/mokira"

  # Forget the PATH receipt separately: pkgutil cleanup would also try to
  # remove its shared install directory when /etc/paths.d is otherwise empty.
  uninstall script:  {
              executable:   "/usr/sbin/pkgutil",
              args:         ["--forget", "ai.mokira.code.path"],
              sudo:         true,
              must_succeed: false,
            },
            pkgutil: "^ai\\.mokira\\.code$",
            delete:  ["/Library/Application Support/Mokira Code", "/private/etc/paths.d/mokira-code"]

  caveats <<~EOS
    Requires macOS 15.5 or later (enforced by the native installer).
    Open a new Terminal window after installation to refresh PATH.
    Run mokira, or join your team's mesh with mokira join '<invite>'.
    Installation requires administrator authorization for shared networking.
    Removing Code retains Amesh services, enrollment, models and your data.
  EOS
end
