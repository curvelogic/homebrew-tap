class Eucalypt < Formula
  desc "Tool for generating, templating and processing YAML, JSON, TOML"
  homepage "https://eucalypt.curvelogic.info/"
  version "0.16.2"

  on_macos do
    if Hardware::CPU.arm?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.2/eucalypt-aarch64-osx.tgz"
      sha256 "404e74ec45e5cf4b44e88408844051a0fccbdff1ce4816d5a1cb6275f30e0cbe"
    end
  end

  on_linux do
    if Hardware::CPU.arm?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.2/eucalypt-aarch64-linux.tgz"
      sha256 "77cd8fab55022ffdf9dbcfb9924b76c733b1ed576dd28c23a93b23d8e02be1f1"
    elsif Hardware::CPU.intel?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.2/eucalypt-x86_64-linux.tgz"
      sha256 "a8e7d62683e76db57a9d4e8ea4c70094bdd8c466f9f287248af0d2f2a13737d7"
    end
  end

  def install
    bin.install "eu"
  end

  test do
    assert_match "eu", shell_output("#{bin}/eu --version").strip
  end
end
