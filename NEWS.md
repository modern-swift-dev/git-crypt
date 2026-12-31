# Change Log

## v0.10.0 (2026-12-31)
* Fix `lock`, `unlock` and `status` for files whose names start with
  whitespace (`lock` and `unlock` failed for the whole repository).
* `lock --all` now reports "this repository is already locked" (and exits
  with status 1, like `lock`) when no key is unlocked, instead of a system
  error in a clone that was never unlocked, or silently succeeding.
* `lock --all` and `status -r` now ignore entries of `.git/git-crypt/keys`
  that can't be keys (directories, or names that aren't key names).
  `lock --all` used to delete such files, and stopped with a system error
  at a directory, leaving the repository partly locked.
* Handle encrypted files with merge conflicts: `status` lists them once
  (instead of once per side of the merge), `status -f` no longer stages
  them (which marked the conflict as resolved), and `lock --force` refuses
  to lock instead of removing the key and leaving them decrypted.
* Fix `status` skipping every file after a symlink or submodule whose name
  contains whitespace.
* Files of 4 GiB or more are now rejected with "file too long to encrypt
  securely" before being encrypted.  They were already impossible to
  encrypt, but git-crypt read them entirely and then failed with a crypto
  error.
* Fix system error messages on Windows: errors from C runtime functions
  (such as `chdir`) showed an unrelated Windows error message, and Windows
  error messages lacked the `: ` separator and ended with a line break.
* Remove the undocumented `refresh` command, which only printed "not yet
  implemented".
* On Windows, key files are now accessible only to the current user (like
  mode 0600 on Unix).  Run `git-crypt unlock` again in each unlocked
  repository to protect keys written by earlier versions.  On every platform,
  overwriting an existing key file now also restricts it.
* Document how to revoke someone's access to future commits by hand
  ("Removing a collaborator" in doc/gpg.md); `rm-gpg-user` points to it.
* The Arch Linux package depends on `openssl-3`.  Arch's `openssl` package is
  now OpenSSL 4, so git-crypt stopped with "cannot open shared object file".

## v0.9.1 (2026-11-13)
* Releases now include installer packages: a `.pkg` for macOS, an
  installer for Windows that adds git-crypt to `PATH`, and `.deb`, `.rpm`,
  Arch Linux and Alpine `.apk` packages for Linux.  The macOS and Linux
  packages include the git-crypt(1) man page.
* Releases now include a statically linked Linux binary (built with musl),
  in a tarball with the man page, that runs on any Linux distribution.

## v0.9.0 (2026-11-13)
* Filter commands now always run `git-crypt` by its bare name, even if
  git-crypt was run by an absolute path, so repositories keep working
  after git-crypt is upgraded or moved.
* Add the `git-crypt.program` git config option to make the filter
  commands run a specific git-crypt binary (e.g. for GUI clients that
  don't inherit the shell's `PATH`).
* Add `git-crypt refresh-filters` to rewrite the filter commands of an
  unlocked repository after changing `git-crypt.program` or moving
  git-crypt.

## v0.8.0 (2025-09-23)
* Remove OpenSSL 1.0 support, fix compilation with OpenSSL 3.
* Avoid use of problematic short GPG key IDs.

## v0.7.0 (2022-04-21)
* Avoid "argument list too long" errors on macOS.
* Fix handling of "-" arguments.
* Minor documentation improvements.

## v0.6.0 (2017-11-26)
* Add support for OpenSSL 1.1 (still works with OpenSSL 1.0).
* Switch to C++11 (gcc 4.9 or higher now required to build).
* Allow GPG to fail on some keys (makes unlock work better if there are
  multiple keys that can unlock the repo but only some are available).
* Allow the repo state directory to be configured with the
  git-crypt.repoStateDir git config option.
* Respect the gpg.program git config option.
* Don't hard code path to git-crypt in .git/config on Linux (ensures
  repo continues to work if git-crypt is moved).
* Ensure git-crypt's gpg files won't be treated as text by Git.
* Minor improvements to build system, documentation.

## v0.5.0 (2015-05-30)
* Drastically speed up lock/unlock when used with Git 1.8.5 or newer.
* Add git-crypt(1) man page (pass `ENABLE_MAN=yes` to make to build).
* Add --trusted option to `git-crypt gpg-add-user` to add user even if
  GPG doesn't trust user's key.
* Improve `git-crypt lock` usability, add --force option.
* Ignore symlinks and other non-files when running `git-crypt status`.
* Fix compilation on old versions of Mac OS X.
* Fix GPG mode when with-fingerprint enabled in gpg.conf.
* Minor bug fixes and improvements to help/error messages.

## v0.4.2 (2015-01-31)
* Fix unlock and lock under Git 2.2.2 and higher.
* Drop support for versions of Git older than 1.7.2.
* Minor improvements to some help/error messages.

## v0.4.1 (2015-01-08)
* Important usability fix to ensure that the .git-crypt directory
  can't be encrypted by accident (see
  [the release notes](RELEASE_NOTES-0.4.1.md) for more information).

## v0.4 (2014-11-16)
(See [the release notes](RELEASE_NOTES-0.4.md) for important details.)
* Add optional GPG support: GPG can be used to share the repository
  between one or more users in lieu of sharing a secret key.
* New workflow: the symmetric key is now stored inside the .git
  directory.  Although backwards compatibility has been preserved
  with repositories created by old versions of git-crypt, the
  commands for setting up a repository have changed.  See the
  release notes file for details.
* Multiple key support: it's now possible to encrypt different parts
  of a repository with different keys.
* Initial `git-crypt status` command to report which files are
  encrypted and to fix problems that are detected.
* Numerous usability, documentation, and error reporting improvements.
* Major internal code improvements that will make future development
  easier.
* Initial experimental Windows support.

## v0.3 (2013-04-05)
* Fix `git-crypt init` on newer versions of Git.  Previously,
  encrypted files were not being automatically decrypted after running
  `git-crypt init` with recent versions of Git.
* Allow `git-crypt init` to be run even if the working tree contains
  untracked files.
* `git-crypt init` now properly escapes arguments to the filter
  commands it configures, allowing both the path to git-crypt and the
  path to the key file to contain arbitrary characters such as spaces.

## v0.2 (2013-01-25)
* Numerous improvements to `git-crypt init` usability.
* Fix gitattributes example in [README](README.md): the old example
  showed a colon after the filename where there shouldn't be one.
* Various build fixes and improvements.

## v0.1 (2012-11-29)
* Initial release.
