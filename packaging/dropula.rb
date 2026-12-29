cask "dropula" do
  version "@VERSION@"
  sha256 "@SHA256@"

  url "https://github.com/creja-it/dropula/releases/download/v#{version}/Dropula-#{version}.zip"
  name "Dropula"
  desc "Floating shelf for files, called by shaking the pointer during a drag"
  homepage "https://github.com/creja-it/dropula"

  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "Dropula.app"

  uninstall quit: "it.creja.dropula"

  zap trash: "~/Library/Application Support/Dropula"
end
