# frozen_string_literal: true

class Objektiv < Formula
  desc "Menu bar utility for switching the default browser"
  homepage "https://github.com/nthloop/Objektiv"
  url "https://github.com/jcamino/Objektiv/archive/refs/tags/v0.0.1.tar.gz"
  sha256 "0a2dda88c67f5a306a144cb889b3f6b56aae4b36e12d7744e54cd1ece54b3ca7"
  license "MIT"
  head "https://github.com/nthloop/Objektiv.git", branch: "master"

  bottle do
    root_url "https://github.com/jcamino/Objektiv/releases/download/v0.0.1"
    sha256 cellar: :any_skip_relocation, all: "88d6e11bcf8ccbf99e392705b8c7a801a9d5768001f172a49dc8460a18cacfac"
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
