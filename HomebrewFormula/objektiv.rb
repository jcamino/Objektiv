# frozen_string_literal: true

class Objektiv < Formula
  desc "Menu bar utility for switching the default browser"
  homepage "https://github.com/nthloop/Objektiv"
  license "MIT"
  head "https://github.com/nthloop/Objektiv.git", branch: "master"

  depends_on xcode: :build
  depends_on macos: :monterey

  deny_network_access!

  def install
    xcodebuild "-project", "Objektiv.xcodeproj",
               "-target", "Objektiv",
               "-configuration", "Release",
               "-arch", Hardware::CPU.arch,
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
    EOS
  end

  test do
    app = prefix/"Applications/Objektiv.app"
    system "/usr/bin/codesign", "--verify", "--strict", app
    assert_equal Hardware::CPU.arch.to_s, shell_output("/usr/bin/lipo -archs #{app}/Contents/MacOS/Objektiv").strip
  end
end
