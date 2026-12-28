class EmacsGpui < Formula
  desc "GNU Emacs with an experimental GPUI (Rust) graphical frontend"
  homepage "https://github.com/merrickluo/emacs"
  url "https://github.com/merrickluo/emacs/archive/72451c0f68be5227038ad28bd43fc05bb787087d.tar.gz"
  sha256 "99869203b6086c45a34abfa6c1d767b3455910380766d8a0bac25272d485d78f"
  version "32.0.50-20261228142221"
  license "GPL-3.0-or-later"
  head "https://github.com/merrickluo/emacs.git", branch: "feature/gpui"

  bottle do
    root_url "https://github.com/merrickluo/homebrew-tap/releases/download/emacs-gpui-32.0.50-20261228142221"
    sha256 arm64_sequoia: "b2cbd8db18e411bd464fab8fa11512ffef18958309e48e39d219be2f1bf860cf"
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
      gcc_lib = Formula["gcc"].opt_lib/"gcc/current"
      gcc_lib = Formula["gcc"].opt_lib/"gcc/#{gcc_ver_major}" unless gcc_lib.exist?
      libgccjit_lib = Formula["libgccjit"].opt_lib/"gcc/current"
      libgccjit_lib = Formula["libgccjit"].opt_lib/"gcc/#{gcc_ver_major}" unless libgccjit_lib.exist?

      gcc_bin = Dir.glob("#{Formula["gcc"].opt_bin}/gcc-*")
                   .select { |p| File.basename(p).match?(/\Agcc-\d+\z/) && File.executable?(p) }
                   .max_by { |p| File.basename(p).delete_prefix("gcc-").to_i }
      emutls_dir = nil
      if gcc_bin
        emutls_path = IO.popen([gcc_bin, "-print-file-name=libemutls_w.a"], err: File::NULL, &:read).strip
        if emutls_path.include?("/") && File.file?(emutls_path)
          emutls_dir = File.expand_path(File.dirname(emutls_path))
        end
      end
      emutls_dir ||= begin
        found = Dir.glob("#{Formula["gcc"].opt_lib}/gcc/current/gcc/*/*/libemutls_w.a").first ||
                Dir.glob("#{Formula["gcc"].opt_lib}/gcc/*/gcc/*/*/libemutls_w.a").first
        File.dirname(found) if found
      end

      ENV.append "CFLAGS", "-I#{Formula["gcc"].opt_include}"
      ENV.append "CFLAGS", "-I#{Formula["libgccjit"].opt_include}"
      ENV.append "LDFLAGS", "-L#{gcc_lib}"
      ENV.append "LDFLAGS", "-L#{libgccjit_lib}"
      ENV.append_path "LIBRARY_PATH", emutls_dir if emutls_dir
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

    if use_native_comp
      gcc_opt_bin = Formula["gcc"].opt_bin
      gcc_opt_lib = Formula["gcc"].opt_lib
      libgccjit_opt_lib = Formula["libgccjit"].opt_lib

      File.write "lisp/site-init.el", <<~LISP
        ;;; site-init.el --- Homebrew native-comp setup -*- lexical-binding: t; no-byte-compile: t -*-

        ;; Resolve GCC's libemutls_w.a directory dynamically when comp loads so
        ;; prebuilt bottles work across macOS Darwin target triples and GCC
        ;; version upgrades, including in `bin/emacs --batch -Q`.
        (with-eval-after-load 'comp
          (when (and (fboundp 'native-comp-available-p)
                     (native-comp-available-p))
            (let* ((default-directory "/")
                   (gcc-bin-dir "#{gcc_opt_bin}")
                   (gcc-lib-dir "#{gcc_opt_lib}")
                   (libgccjit-lib-dir "#{libgccjit_opt_lib}")
                   (gcc-candidates nil)
                   (gcc nil)
                   (emutls nil)
                   (emutls-dir nil))
              (dolist (p (file-expand-wildcards (concat gcc-bin-dir "/gcc-[0-9]*")))
                (when (and (string-match-p "/gcc-[0-9]+\\\\'" p)
                           (file-executable-p p))
                  (push p gcc-candidates)))
              (setq gcc (car (last (sort gcc-candidates #'string-version-lessp))))
              (when gcc
                (setq emutls
                      (with-temp-buffer
                        (when (eql 0 (ignore-errors
                                       (call-process gcc nil t nil
                                                     "-print-file-name=libemutls_w.a")))
                          (string-trim (buffer-string))))))
              (setq emutls-dir
                    (or (when (and emutls
                                   (string-match-p "/" emutls)
                                   (file-exists-p emutls))
                          (directory-file-name
                           (expand-file-name (file-name-directory emutls))))
                        (let ((found (or (car (file-expand-wildcards
                                               (concat gcc-lib-dir "/gcc/current/gcc/*/*/libemutls_w.a")))
                                         (car (file-expand-wildcards
                                               (concat gcc-lib-dir "/gcc/*/gcc/*/*/libemutls_w.a"))))))
                          (when found
                            (directory-file-name
                             (expand-file-name (file-name-directory found)))))))
              (dolist (dir (list emutls-dir
                                 (concat gcc-lib-dir "/gcc/current")
                                 (concat libgccjit-lib-dir "/gcc/current")
                                 "#{HOMEBREW_PREFIX}/lib/gcc/current"
                                 "#{HOMEBREW_PREFIX}/lib"))
                (when (and dir (file-directory-p dir))
                  (add-to-list 'native-comp-driver-options (concat "-L" dir) t))))))
      LISP
    end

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
      <<~SH
        _gcc_lib="#{Formula["gcc"].opt_lib}/gcc/current"
        _libgccjit_lib="#{Formula["libgccjit"].opt_lib}/gcc/current"
        _emutls_dir=""
        for _gcc in "#{Formula["gcc"].opt_bin}"/gcc-[0-9]*; do
          case "${_gcc##*/}" in
            gcc-*[!0-9]*) continue ;;
          esac
          if [ -x "$_gcc" ]; then
            _emutls_file="$("$_gcc" -print-file-name=libemutls_w.a 2>/dev/null)"
            case "$_emutls_file" in
              */*)
                if [ -f "$_emutls_file" ]; then
                  _emutls_dir="$(cd "$(dirname "$_emutls_file")" && pwd)"
                  break
                fi
                ;;
            esac
          fi
        done
        if [ -z "$_emutls_dir" ]; then
          for _f in "$_gcc_lib"/gcc/*/*/libemutls_w.a "#{Formula["gcc"].opt_lib}"/gcc/*/gcc/*/*/libemutls_w.a; do
            if [ -f "$_f" ]; then
              _emutls_dir="$(dirname "$_f")"
              break
            fi
          done
        fi
        _nc_lib_path="$_gcc_lib:$_libgccjit_lib"
        if [ -n "$_emutls_dir" ]; then
          _nc_lib_path="$_emutls_dir:$_nc_lib_path"
        fi
        export LIBRARY_PATH="${_nc_lib_path}${LIBRARY_PATH:+:$LIBRARY_PATH}"
      SH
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

    if shell_output("#{bin}/emacs -Q --batch --eval='(princ (and (fboundp (quote native-comp-available-p)) (native-comp-available-p)))'").strip == "t"
      driver_check = <<~LISP
        (progn
          (require (quote comp))
          (let ((found nil))
            (dolist (opt native-comp-driver-options)
              (when (and (string-prefix-p "-L" opt)
                         (file-exists-p (expand-file-name "libemutls_w.a" (substring opt 2))))
                (setq found t)))
            (unless found
              (error "No -L dir with libemutls_w.a in native-comp-driver-options: %S"
                     native-comp-driver-options))))
      LISP
      system "env", "-u", "LIBRARY_PATH", bin/"emacs", "-Q", "--batch", "--eval", driver_check

      (testpath/"nc-test.el").write <<~LISP
        ;;; -*- lexical-binding: t; -*-
        (defun emacs-gpui-nc-test (x)
          (+ x 1))
      LISP
      eln_cache = testpath/"eln-cache"
      eln_cache.mkpath
      compile_expr = <<~LISP
        (progn
          (setq native-comp-eln-load-path (list "#{eln_cache}/"))
          (native-compile "#{testpath}/nc-test.el" "#{testpath}/nc-test.eln"))
      LISP
      system "env", "-u", "LIBRARY_PATH", bin/"emacs", "-Q", "--batch", "--eval", compile_expr
      assert_predicate testpath/"nc-test.eln", :exist?
    end
  end
end
