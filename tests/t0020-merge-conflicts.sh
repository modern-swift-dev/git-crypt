# Encrypted files with merge conflicts: the index has up to three entries
# (stages 1-3) for them, and 'git checkout' refuses to check them out.

# Leaves an unlocked repository in the middle of a merge, with conflicts in
# secret.txt (encrypted) and public.txt (not encrypted).
new_conflicted_repo ()
{
	new_encrypted_repo
	echo 'base' > secret.txt
	echo 'base' > public.txt
	git add secret.txt public.txt
	git commit -q -m 'Base'
	git checkout -q -b other
	echo 'theirs' > secret.txt
	echo 'theirs' > public.txt
	git commit -q -a -m 'Theirs'
	git checkout -q main
	echo 'ours' > secret.txt
	echo 'ours' > public.txt
	git commit -q -a -m 'Ours'
	if git merge -q other >/dev/null 2>&1; then
		fail "merge unexpectedly succeeded"
	fi
}

scenario_status_lists_conflicted_file_once ()
{
	new_conflicted_repo
	run git-crypt status
	assert_status 0
	assert_eq "$(printf 'not encrypted: .gitattributes\nnot encrypted: public.txt\n    encrypted: secret.txt')" "$stdout"
}

scenario_lock_force_refuses_without_changing_anything ()
{
	new_conflicted_repo
	run git-crypt lock --force
	assert_status 1
	assert_contains "$stderr" "merge conflicts"
	assert_contains "$stderr" "secret.txt"
	assert_not_contains "$stderr" "public.txt"
	[ -e .git/git-crypt/keys/default ] || fail "key removed"
	run git-crypt status -r
	assert_status 0
	assert_eq "default: unlocked" "$stdout"
	run git ls-files -u -- secret.txt
	[ -n "$stdout" ] || fail "conflict resolved"
}

scenario_lock_all_force_refuses_without_changing_anything ()
{
	new_conflicted_repo
	run git-crypt lock --all --force
	assert_status 1
	assert_contains "$stderr" "secret.txt"
	run git-crypt status -r
	assert_status 0
	assert_eq "default: unlocked" "$stdout"
}

scenario_lock_force_after_aborting_the_merge ()
{
	new_conflicted_repo
	git merge --abort
	run git-crypt lock --force
	assert_status 0
	assert_file_encrypted secret.txt
}

scenario_status_f_does_not_resolve_conflict ()
{
	new_repo
	git-crypt init >/dev/null 2>&1
	# Committed before .gitattributes, so the merge base is not encrypted.
	echo 'base' > secret.txt
	git add secret.txt
	git commit -q -m 'Base'
	echo 'secret* filter=git-crypt diff=git-crypt' > .gitattributes
	git add .gitattributes
	git commit -q -m 'Add .gitattributes'
	git checkout -q -b other
	echo 'theirs' > secret.txt
	git commit -q -a -m 'Theirs'
	git checkout -q main
	echo 'ours' > secret.txt
	git commit -q -a -m 'Ours'
	if git merge -q other >/dev/null 2>&1; then
		fail "merge unexpectedly succeeded"
	fi

	run git-crypt status -f
	assert_status 1
	assert_contains "$stderr" "secret.txt: cannot stage encrypted version because it has merge conflicts"
	run git ls-files -u -- secret.txt
	[ -n "$stdout" ] || fail "conflict resolved"
}
