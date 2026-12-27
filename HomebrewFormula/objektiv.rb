# frozen_string_literal: true

class Objektiv < Formula
  desc "Menu bar utility for switching the default browser"
  homepage "https://github.com/nthloop/Objektiv"
  url "https://github.com/jcamino/Objektiv/archive/refs/tags/v0.0.2.tar.gz"
  sha256 "83758f1b40b6d686c6e05482fbbcd6caee3f34a8edc18384cfbc0e8cd99d922d"
  license "MIT"
  head "https://github.com/nthloop/Objektiv.git", branch: "master"

  bottle do
    root_url "https://github.com/jcamino/Objektiv/releases/download/v0.0.2"
    sha256 cellar: :any_skip_relocation, all: "8f178a2b7bcf1717d75abbb79b4021779727ea9e8b86551c76a650531740a17f"
  end

  depends_on xcode: :build
  depends_on macos: :monterey

  deny_network_access!

  def install
    # Both architectures, because one bottle serves every Mac.
    xcodebuild "-project", "Objektiv.xcodeproj",
               "-target", "Objektiv",
               "-configuration", "Release",
               "ARCHS=arm64 x86_64",
               "SYMROOT=build",
               "CODE_SIGN_IDENTITY=-"

    # Anywhere outside a folder called Applications, the app offers to move itself.
    (prefix/"Applications").install "build/Release/Objektiv.app"
  end

  def caveats
    <<~EOS
      To start Objektiv:
        open #{opt_prefix}/Applications/Objektiv.app

      To list it in your Applications folder:
        ln -s #{opt_prefix}/Applications/Objektiv.app /Applications/

      Every version gets its own folder. So after an upgrade, quit Objektiv and
      open it again. If you use "Launch on Login", turn it off and on again too.
    EOS
  end

  test do
    app = prefix/"Applications/Objektiv.app"
    system "/usr/bin/codesign", "--verify", "--strict", app
    archs = shell_output("/usr/bin/lipo -archs #{app}/Contents/MacOS/Objektiv").split
    assert_equal %w[arm64 x86_64], archs.sort
  end
end
