# git-crypt lock --all: locks every installed key, and only installed keys.

# A repository with the default key and a "prod" key, each encrypting one
# committed file.
new_two_key_repo ()
{
	new_repo "$@"
	git-crypt init >/dev/null 2>&1
	git-crypt init -k prod >/dev/null 2>&1
	printf 'secret* filter=git-crypt diff=git-crypt\nprod* filter=git-crypt-prod diff=git-crypt-prod\n' > .gitattributes
	echo 'default secret' > secret.txt
	echo 'prod secret' > prod.txt
	git add .
	git commit -q -m 'Add files'
}

assert_fully_locked ()
{
	assert_file_encrypted secret.txt
	assert_file_encrypted prod.txt
	[ ! -e .git/git-crypt/keys/default ] || fail "default key not removed"
	[ ! -e .git/git-crypt/keys/prod ] || fail "prod key not removed"
	run git config --get-regexp '^(filter|diff)\.git-crypt'
	assert_eq "" "$stdout" "filters left configured"
}

scenario_locks_every_key ()
{
	new_two_key_repo
	run git-crypt lock --all
	assert_status 0
	assert_fully_locked
}

scenario_already_locked_repo_fails_like_plain_lock ()
{
	new_two_key_repo
	git-crypt lock --all
	run git-crypt lock --all
	assert_status 1
	assert_eq "Error: this repository is already locked." "$stderr"
}

scenario_never_unlocked_clone_fails_like_plain_lock ()
{
	new_two_key_repo origin
	cd "$SCENARIO_TMP"
	git clone -q origin clone
	cd clone
	[ ! -e .git/git-crypt ] || fail "clone has internal state"
	run git-crypt lock --all
	assert_status 1
	assert_eq "Error: this repository is already locked." "$stderr"
}

scenario_keeps_stray_files_in_keys_directory ()
{
	new_two_key_repo
	echo 'not a key' > .git/git-crypt/keys/notes.txt
	echo 'not a key' > .git/git-crypt/keys/.DS_Store
	run git-crypt lock --all
	assert_status 0
	assert_fully_locked
	assert_file_content .git/git-crypt/keys/notes.txt 'not a key'
	assert_file_content .git/git-crypt/keys/.DS_Store 'not a key'
}

scenario_skips_stray_directory_in_keys_directory ()
{
	new_two_key_repo
	# Sorts between "default" and "prod", so a failure would lock only some keys.
	mkdir .git/git-crypt/keys/old
	run git-crypt lock --all
	assert_status 0
	assert_fully_locked
	[ -d .git/git-crypt/keys/old ] || fail "stray directory removed"
}

scenario_stray_entries_alone_count_as_locked ()
{
	new_two_key_repo
	git-crypt lock --all
	mkdir .git/git-crypt/keys/old
	echo 'not a key' > .git/git-crypt/keys/notes.txt
	run git-crypt lock --all
	assert_status 1
	assert_contains "$stderr" "already locked"
	run git-crypt lock --all --if-unlocked
	assert_status 0
}
