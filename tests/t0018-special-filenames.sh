# Files whose names start with a space: `git ls-files` separates the name
# from the preceding field with exactly one character, so any whitespace
# after it belongs to the name.  (No tab test: tabs aren't allowed in
# Windows filenames.)

new_repo_with_leading_space_file ()
{
	new_encrypted_repo "$@"
	echo '*secret* filter=git-crypt diff=git-crypt' >> .gitattributes
	echo 'leading space' > ' secret.txt'
	echo 'plain' > secret.txt
	git add -A
	git commit -q -m 'Add files'
	git-crypt export-key "$SCENARIO_TMP/key"
}

scenario_lock_and_unlock_file_with_leading_space ()
{
	new_repo_with_leading_space_file
	run git-crypt lock
	assert_status 0
	assert_file_encrypted ' secret.txt'
	assert_file_encrypted secret.txt

	run git-crypt unlock "$SCENARIO_TMP/key"
	assert_status 0
	assert_file_content ' secret.txt' 'leading space'
	assert_file_content secret.txt 'plain'
}

scenario_unlock_clone_with_file_with_leading_space ()
{
	new_repo_with_leading_space_file origin
	cd "$SCENARIO_TMP"
	git clone -q origin clone
	cd clone
	run git-crypt unlock "$SCENARIO_TMP/key"
	assert_status 0
	assert_file_content ' secret.txt' 'leading space'
	assert_file_content secret.txt 'plain'
}

scenario_status_prints_leading_space ()
{
	new_repo_with_leading_space_file
	run git-crypt status -e
	assert_status 0
	assert_contains "$stdout" '    encrypted:  secret.txt'
}

scenario_status_f_fixes_file_with_leading_space ()
{
	new_repo
	git-crypt init >/dev/null 2>&1
	echo 'committed in the clear' > ' secret.txt'
	git add ' secret.txt'
	git commit -q -m 'Add file before .gitattributes'
	echo '*secret* filter=git-crypt diff=git-crypt' > .gitattributes
	git add .gitattributes
	git commit -q -m 'Add .gitattributes'

	run git-crypt status -f
	assert_status 0
	assert_contains "$stdout" ' secret.txt: staged encrypted version'
	assert_blob_encrypted ': secret.txt'
}

# A symlink (or submodule) is skipped by status; the files after it must
# still be listed even if its name contains a space.
scenario_status_lists_files_after_symlink_with_space ()
{
	new_encrypted_repo
	# A symlink index entry, without needing symlink support in the filesystem.
	blob=$(printf 'secret.txt' | git hash-object -w --stdin)
	git update-index --add --cacheinfo 120000,"$blob",'my link'
	echo 'top secret' > secret.txt
	git add secret.txt
	git commit -q -m 'Add files'
	run git-crypt status
	assert_status 0
	assert_contains "$stdout" '    encrypted: secret.txt'
	assert_not_contains "$stdout" 'my link'
}
