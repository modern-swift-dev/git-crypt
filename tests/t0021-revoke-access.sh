# The manual procedure for revoking access, documented in doc/gpg.md
# ("Removing a collaborator"): move the files to a new key, and take the
# removed person off the old key.  Each step below matches the doc.

# clone_to DIR: clones $SCENARIO_TMP/origin into $SCENARIO_TMP/DIR and cds into it.
clone_to ()
{
	cd "$SCENARIO_TMP"
	git clone -q origin "$1"
	cd "$1"
}

# secret_home FPR: prints a new GNUPGHOME holding only the secret key FPR.
secret_home ()
{
	local home
	home=$(new_gnupghome)
	gpg --batch --export-secret-keys "$1" | GNUPGHOME=$home gpg --batch --quiet --import 2>/dev/null
	echo "$home"
}

# Switches the files of the current repository from the default key to a new
# key "v2", like the doc says (steps 1 to 3).
rotate_to_v2 ()
{
	git-crypt init -k v2 >/dev/null 2>&1
	echo 'secret* filter=git-crypt-v2 diff=git-crypt-v2' > .gitattributes
	git add .gitattributes
	git add --renormalize .
	git commit -q -m 'Encrypt secrets with key v2'
}

scenario_removed_gpg_user_cannot_read_new_commits ()
{
	local alice bob alice_home bob_home
	alice=$(gpg_gen_key Alice alice@example.com)
	bob=$(gpg_gen_key Bob bob@example.com)
	new_encrypted_repo origin
	echo 'old secret' > secret.txt
	git add secret.txt
	git commit -q -m 'Add secret'
	git-crypt add-gpg-user --trusted "$alice" >/dev/null
	git-crypt add-gpg-user --trusted "$bob" >/dev/null
	# What Bob keeps from having unlocked the repository before.
	git-crypt export-key "$SCENARIO_TMP/bob-old.key"

	rotate_to_v2
	git-crypt add-gpg-user -k v2 --trusted "$alice" >/dev/null
	git rm -q ".git-crypt/keys/default/0/$bob.gpg"
	git commit -q -m 'Remove Bob from the old key'
	echo 'new secret' > secret.txt
	git commit -q -a -m 'Change secret'

	assert_blob_encrypted HEAD:secret.txt
	run git-crypt ls-gpg-users
	assert_not_contains "$stdout" "$bob"

	# Alice unlocks both keys and reads old and new commits.
	alice_home=$(secret_home "$alice")
	clone_to alice
	GNUPGHOME=$alice_home run git-crypt unlock
	assert_status 0
	run git-crypt status -r
	assert_eq "$(printf 'default: unlocked\nv2: unlocked')" "$stdout"
	assert_file_content secret.txt 'new secret'
	git checkout -q HEAD~4
	assert_file_content secret.txt 'old secret'

	# Bob can't unlock with GPG any more...
	bob_home=$(secret_home "$bob")
	clone_to bob
	GNUPGHOME=$bob_home run git-crypt unlock
	assert_status 1
	assert_contains "$stderr" "no GPG secret key available"
	# ...and his old key doesn't decrypt what was committed after the rotation.
	run git-crypt unlock "$SCENARIO_TMP/bob-old.key"
	assert_status 0
	assert_file_encrypted secret.txt
	# History from before the rotation stays readable to him (unavoidable).
	git checkout -q HEAD~4
	assert_file_content secret.txt 'old secret'
}

scenario_removed_symmetric_key_holder_cannot_read_new_commits ()
{
	new_encrypted_repo origin
	echo 'old secret' > secret.txt
	git add secret.txt
	git commit -q -m 'Add secret'
	# Alice and Bob were both given this key.
	git-crypt export-key "$SCENARIO_TMP/old.key"

	rotate_to_v2
	echo 'new secret' > secret.txt
	git commit -q -a -m 'Change secret'
	# Only Alice is given the new key.
	git-crypt export-key -k v2 "$SCENARIO_TMP/v2.key"

	# Alice unlocks with both key files and reads old and new commits.
	clone_to alice
	run git-crypt unlock "$SCENARIO_TMP/old.key" "$SCENARIO_TMP/v2.key"
	assert_status 0
	assert_file_content secret.txt 'new secret'
	git checkout -q HEAD~2
	assert_file_content secret.txt 'old secret'

	# Bob's old key doesn't decrypt what was committed after the rotation.
	clone_to bob
	run git-crypt unlock "$SCENARIO_TMP/old.key"
	assert_status 0
	assert_file_encrypted secret.txt
}

scenario_remaining_collaborator_with_existing_clone_unlocks_again ()
{
	local alice alice_home
	alice=$(gpg_gen_key Alice alice@example.com)
	new_encrypted_repo origin
	echo 'old secret' > secret.txt
	git add secret.txt
	git commit -q -m 'Add secret'
	git-crypt add-gpg-user --trusted "$alice" >/dev/null

	alice_home=$(secret_home "$alice")
	clone_to alice
	GNUPGHOME=$alice_home git-crypt unlock

	cd "$SCENARIO_TMP/origin"
	rotate_to_v2
	git-crypt add-gpg-user -k v2 --trusted "$alice" >/dev/null
	echo 'new secret' > secret.txt
	git commit -q -a -m 'Change secret'

	# After pulling, the files encrypted with v2 can't be decrypted yet...
	cd "$SCENARIO_TMP/alice"
	git pull -q
	assert_file_encrypted secret.txt
	run git-crypt status -r
	assert_eq "$(printf 'default: unlocked\nv2: locked')" "$stdout"
	# ...until Alice unlocks again.
	GNUPGHOME=$alice_home run git-crypt unlock
	assert_status 0
	assert_file_content secret.txt 'new secret'
}

scenario_rm_gpg_user_points_to_the_procedure ()
{
	new_encrypted_repo
	run git-crypt rm-gpg-user alice@example.com
	assert_status 1
	assert_contains "$stderr" "rm-gpg-user is not yet implemented"
	assert_contains "$stderr" "doc/gpg.md#removing-a-collaborator"
}
