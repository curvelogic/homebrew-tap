class Eucalypt < Formula
  desc "Tool for generating, templating and processing YAML, JSON, TOML"
  homepage "https://eucalypt.curvelogic.info/"
  version "0.16.4"

  on_macos do
    if Hardware::CPU.arm?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.4/eucalypt-aarch64-osx.tgz"
      sha256 "5ea449f50a472078f5b5ac576f53bda394f657f9c62013a131524088a7d02d5c"
    end
  end

  on_linux do
    if Hardware::CPU.arm?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.4/eucalypt-aarch64-linux.tgz"
      sha256 "ae08ef70475b1e5e31e05d94ffcc0c4c73c6125927b33684ae94f4571866e185"
    elsif Hardware::CPU.intel?
      url "https://github.com/curvelogic/eucalypt/releases/download/0.16.4/eucalypt-x86_64-linux.tgz"
      sha256 "7ae853680e3be169fe5373d56cd0c0b3d0bea0d2cf5c2c3411b3dade979694dd"
    end
  end

  def install
    bin.install "eu"
  end

  test do
    assert_match "eu", shell_output("#{bin}/eu --version").strip
  end
end
