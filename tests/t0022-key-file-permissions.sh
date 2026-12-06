# Key files that git-crypt writes are accessible only by the current user:
# mode 0600 on Unix; on Windows, owned by the current user, with a single
# access control entry granting the current user full control, and nothing
# inherited.  Also when git-crypt overwrites a key file that was readable by
# others.

on_windows ()
{
	case "$(uname -s)" in
		MINGW*|MSYS*|CYGWIN*) return 0 ;;
		*) return 1 ;;
	esac
}

lowercase ()
{
	tr '[:upper:]' '[:lower:]'
}

# Runs a Windows program without MSYS2 turning its /switches (or paths) into
# Windows paths.
win ()
{
	MSYS2_ARG_CONV_EXCL='*' "$@" | tr -d '\r'
}

assert_protected ()
{
	# assert_protected PATH
	[ -f "$1" ] || fail "$1 does not exist"
	if on_windows; then
		local path aces owner
		path=$(cygpath -w "$1")
		# icacls prints "PATH DOMAIN\user:(F)", one access control entry per line,
		# with (I) marking an inherited one.
		aces=$(win icacls "$path" | grep -F ':(')
		assert_eq 1 "$(printf '%s\n' "$aces" | wc -l | tr -d ' ')" "number of access control entries of $1: [$aces]"
		assert_contains "$(printf '%s' "$aces" | lowercase)" "\\$(printf '%s' "$USERNAME" | lowercase):(f)"
		assert_not_contains "$aces" "(I)"
		owner=$(win powershell -NoProfile -Command "(Get-Acl -LiteralPath '$path').Owner")
		case "$(printf '%s' "$owner" | lowercase)" in
			*"\\$(printf '%s' "$USERNAME" | lowercase)") ;;
			*) fail "owner of $1 is [$owner], not the current user [$USERNAME]" ;;
		esac
	else
		assert_eq "-rw-------" "$(ls -l "$1" | cut -c1-10)" "permissions of $1"
	fi
}

# Makes PATH accessible to others: mode 0644, or on Windows the ACL that the
# directory gives new files.
make_loose ()
{
	if on_windows; then
		win icacls "$(cygpath -w "$1")" /reset >/dev/null
		case "$(win icacls "$(cygpath -w "$1")")" in
			*"(I)"*) ;;
			*) fail "could not give $1 an inherited ACL" ;;
		esac
	else
		chmod 644 "$1"
	fi
}

scenario_init_protects_the_key ()
{
	new_encrypted_repo
	assert_protected .git/git-crypt/keys/default
}

scenario_unlock_protects_the_key ()
{
	new_encrypted_repo origin
	echo 'top secret' > secret.txt
	git add secret.txt
	git commit -q -m 'Add secret'
	git-crypt export-key "$SCENARIO_TMP/key"
	cd "$SCENARIO_TMP"
	git clone -q origin clone
	cd clone
	git-crypt unlock "$SCENARIO_TMP/key"
	assert_protected .git/git-crypt/keys/default
}

scenario_unlock_protects_an_existing_loose_key ()
{
	new_encrypted_repo
	git-crypt export-key "$SCENARIO_TMP/key"
	make_loose .git/git-crypt/keys/default
	run git-crypt unlock "$SCENARIO_TMP/key"
	assert_status 0
	assert_protected .git/git-crypt/keys/default
}

scenario_export_key_protects_the_file ()
{
	new_encrypted_repo
	git-crypt export-key "$SCENARIO_TMP/key"
	assert_protected "$SCENARIO_TMP/key"
}

scenario_export_key_protects_an_existing_loose_file ()
{
	new_encrypted_repo
	echo 'old contents' > "$SCENARIO_TMP/key"
	make_loose "$SCENARIO_TMP/key"
	git-crypt export-key "$SCENARIO_TMP/key"
	assert_protected "$SCENARIO_TMP/key"
}

scenario_keygen_protects_the_file ()
{
	cd "$SCENARIO_TMP"
	git-crypt keygen "$SCENARIO_TMP/key" >/dev/null
	assert_protected "$SCENARIO_TMP/key"
}
