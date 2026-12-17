class EmacsGpui < Formula
  desc "GNU Emacs with an experimental GPUI (Rust) graphical frontend"
  homepage "https://github.com/merrickluo/emacs"
  url "https://github.com/merrickluo/emacs/archive/907d7d63a4f573aed89e370e10e3e151273df446.tar.gz"
  sha256 "9bc1fce24e57f287ddefaf586b562a1171c7bd1dc42aba74b905f959d02bba8b"
  version "32.0.50-20261217.907d7d6"
  license "GPL-3.0-or-later"
  head "https://github.com/merrickluo/emacs.git", branch: "feature/gpui"

  bottle do
    root_url "https://github.com/merrickluo/homebrew-tap/releases/download/emacs-gpui-32.0.50-20261217.907d7d6"
    sha256 arm64_sequoia: "f79c4658c829c8c8327093417aba1f6d3843cafc7eb6f34c8aac4c2b710011de"
  end

  depends_on :macos
  conflicts_with "emacs", because: "both install 'emacs' binaries"

  option "without-native-comp", "Build without native compilation"
  option "with-native-comp-aot", "Ahead-of-time native-compile all bundled Lisp files (slow on macOS)"

  depends_on "autoconf" => :build
  depends_on "automake" => :build
  depends_on "pkgconf" => :build
  depends_on "rust" => :build
  depends_on "texinfo" => :build

  depends_on "giflib"
  depends_on "gmp"
  depends_on "gnutls"
  depends_on "harfbuzz"
  depends_on "jpeg-turbo"
  depends_on "libpng"
  depends_on "librsvg"
  depends_on "libtiff"
  depends_on "sqlite"
  depends_on "tree-sitter"
  depends_on "webp"

  if build.with?("native-comp") || build.with?("native-comp-aot")
    depends_on "gcc"
    depends_on "libgccjit"
  end

  uses_from_macos "libxml2"
  uses_from_macos "ncurses"
  uses_from_macos "zlib"

  def install
    args = %W[
      --disable-build-details
      --disable-silent-rules
      --enable-locallisppath=#{HOMEBREW_PREFIX}/share/emacs/site-lisp
      --infodir=#{info}/emacs
      --prefix=#{prefix}
      --with-gpui
      --without-ns
      --without-x
      --with-gnutls
      --with-modules
      --with-rsvg
      --with-png
      --with-jpeg
      --with-gif
      --with-tiff
      --with-webp
      --with-sqlite3
      --with-tree-sitter
      --with-xml2
    ]

    use_native_comp = build.with?("native-comp") || build.with?("native-comp-aot")

    if use_native_comp
      gcc_ver_major = (Formula["gcc"].any_installed_version || Formula["gcc"].version).major
      gcc_lib = Formula["gcc"].opt_lib/"gcc/#{gcc_ver_major}"
      libgccjit_lib = Formula["libgccjit"].opt_lib/"gcc/#{gcc_ver_major}"

      ENV.append "CFLAGS", "-I#{Formula["gcc"].opt_include}"
      ENV.append "CFLAGS", "-I#{Formula["libgccjit"].opt_include}"
      ENV.append "LDFLAGS", "-L#{gcc_lib}"
      ENV.append "LDFLAGS", "-L#{libgccjit_lib}"
      ENV.append_path "LIBRARY_PATH", gcc_lib
      ENV.append_path "LIBRARY_PATH", libgccjit_lib
      ENV.append_path "LIBRARY_PATH", "#{MacOS.sdk_path}/usr/lib"

      args << if build.with?("native-comp-aot")
        "--with-native-compilation=aot"
      else
        "--with-native-compilation"
      end
    else
      args << "--without-native-compilation"
    end

    File.write "lisp/site-load.el", <<~LISP
      (setq exec-path (delete nil (mapcar (lambda (elt) (unless (string-match-p "Homebrew/shims" elt) elt)) exec-path)))
    LISP

    system "./autogen.sh"
    system "./configure", *args
    system "make", "-j#{ENV.make_jobs}"
    system "make", "install"

    emacs_bin = (bin/"emacs").realpath
    rpaths = Utils.safe_popen_read("otool", "-l", emacs_bin)
                  .scan(/cmd LC_RPATH\n\s+cmdsize \d+\n\s+path (\S+)/)
                  .flatten
    rpaths.each do |rp|
      if rp.start_with?(buildpath.to_s, "@loader_path/../rust/")
        system "install_name_tool", "-delete_rpath", rp, emacs_bin
      end
    end
    if Hardware::CPU.arm?
      system "codesign", "-s", "-", "-f", emacs_bin
      system "codesign", "-s", "-", "-f", lib/"libemacs_gpui.dylib"
    end

    app_dir = prefix/"Emacs.app"
    contents = app_dir/"Contents"
    macos_dir = contents/"MacOS"
    resources_dir = contents/"Resources"
    macos_dir.mkpath
    resources_dir.mkpath

    cp buildpath/"nextstep/Cocoa/Emacs.base/Contents/Resources/Emacs.icns", resources_dir/"Emacs.icns"
    (contents/"PkgInfo").write "APPL????"
    (contents/"Info.plist").write <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
        <key>CFBundleDevelopmentRegion</key>
        <string>English</string>
        <key>CFBundleDisplayName</key>
        <string>Emacs</string>
        <key>CFBundleExecutable</key>
        <string>Emacs</string>
        <key>CFBundleIconFile</key>
        <string>Emacs.icns</string>
        <key>CFBundleIdentifier</key>
        <string>org.gnu.Emacs.gpui</string>
        <key>CFBundleInfoDictionaryVersion</key>
        <string>6.0</string>
        <key>CFBundleName</key>
        <string>Emacs</string>
        <key>CFBundlePackageType</key>
        <string>APPL</string>
        <key>CFBundleShortVersionString</key>
        <string>#{version}</string>
        <key>CFBundleVersion</key>
        <string>#{version}</string>
        <key>LSApplicationCategoryType</key>
        <string>public.app-category.developer-tools</string>
        <key>NSHighResolutionCapable</key>
        <true/>
        <key>NSPrincipalClass</key>
        <string>NSApplication</string>
      </dict>
      </plist>
    XML

    native_comp_env = if use_native_comp
      "export LIBRARY_PATH=\"#{gcc_lib}:#{libgccjit_lib}${LIBRARY_PATH:+:$LIBRARY_PATH}\"\n"
    else
      ""
    end

    (macos_dir/"Emacs").write <<~SH
      #!/bin/sh
      export PATH="#{HOMEBREW_PREFIX}/bin:#{HOMEBREW_PREFIX}/sbin:$PATH"
      #{native_comp_env}case "$1" in
        -psn_*) shift ;;
      esac
      exec "#{opt_bin}/emacs" "$@"
    SH
    chmod 0755, macos_dir/"Emacs"
  end

  def caveats
    <<~EOS
      Emacs.app was installed to:
        #{opt_prefix}/Emacs.app

      To make it appear in Spotlight / Applications, create a Finder alias:
        osascript -e 'tell application "Finder" to make alias file to POSIX file "#{opt_prefix}/Emacs.app" at POSIX file "/Applications"'

      Or create a symlink (note Spotlight may not index symlinks):
        ln -s #{opt_prefix}/Emacs.app /Applications/Emacs.app
    EOS
  end

  test do
    assert_predicate prefix/"Emacs.app/Contents/MacOS/Emacs", :executable?
    assert_predicate prefix/"Emacs.app/Contents/Info.plist", :exist?
    assert_equal "4", shell_output("#{bin}/emacs --batch --eval='(princ (+ 2 2))'").strip
    assert_equal "t", shell_output("#{bin}/emacs --batch --eval='(princ (featurep (quote gpui)))'").strip
  end
end
