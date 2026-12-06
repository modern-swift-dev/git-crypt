/*
 * Copyright 2014 Andrew Ayer
 *
 * This file is part of git-crypt.
 *
 * git-crypt is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * git-crypt is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with git-crypt.  If not, see <http://www.gnu.org/licenses/>.
 *
 * Additional permission under GNU GPL version 3 section 7:
 *
 * If you modify the Program, or any covered work, by linking or
 * combining it with the OpenSSL project's OpenSSL library (or a
 * modified version of that library), containing parts covered by the
 * terms of the OpenSSL or SSLeay licenses, the licensors of the Program
 * grant you additional permission to convey the resulting work.
 * Corresponding Source for a non-source form of such a combination
 * shall include the source code for the parts of OpenSSL used as well
 * as that of the covered work.
 */

#include <io.h>
#include <stdio.h>
#include <fcntl.h>
#include <windows.h>
#include <aclapi.h>
#include <vector>
#include <cstring>
#include <algorithm>

std::string Win32_error::message () const
{
	std::string	mesg(action);
	if (!target.empty()) {
		mesg += ": ";
		mesg += target;
	}
	if (error) {
		mesg += ": ";
		LPSTR	error_message = nullptr;
		const DWORD	len = FormatMessageA(
			FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS,
			nullptr,
			static_cast<DWORD>(error),
			MAKELANGID(LANG_NEUTRAL, SUBLANG_DEFAULT),
			reinterpret_cast<LPSTR>(&error_message),
			0,
			nullptr);
		if (len) {
			std::string	text(error_message, len);
			LocalFree(error_message);
			// FormatMessage ends the text with a newline ("\r\n")
			while (!text.empty() && (text[text.size() - 1] == '\n' || text[text.size() - 1] == '\r')) {
				text.erase(text.size() - 1);
			}
			mesg += text;
		} else {
			mesg += "error " + std::to_string(static_cast<unsigned long>(static_cast<DWORD>(error)));
		}
	}
	return mesg;
}

void	temp_fstream::open (std::ios_base::openmode mode)
{
	close();

	char			tmpdir[MAX_PATH + 1];

	DWORD			ret = GetTempPath(sizeof(tmpdir), tmpdir);
	if (ret == 0) {
		throw Win32_error("GetTempPath", "", GetLastError());
	} else if (ret > sizeof(tmpdir) - 1) {
		throw Win32_error("GetTempPath", "", ERROR_BUFFER_OVERFLOW);
	}

	char			tmpfilename[MAX_PATH + 1];
	if (GetTempFileName(tmpdir, TEXT("git-crypt"), 0, tmpfilename) == 0) {
		throw Win32_error("GetTempFileName", "", GetLastError());
	}

	filename = tmpfilename;

	std::fstream::open(filename.c_str(), mode);
	if (!std::fstream::is_open()) {
		DeleteFile(filename.c_str());
		throw System_error("std::fstream::open", filename, 0);
	}
}

void	temp_fstream::close ()
{
	if (std::fstream::is_open()) {
		std::fstream::close();
		DeleteFile(filename.c_str());
	}
}

void	mkdir_parent (const std::string& path)
{
	std::string::size_type		slash(path.find('/', 1));
	while (slash != std::string::npos) {
		std::string		prefix(path.substr(0, slash));
		if (GetFileAttributes(prefix.c_str()) == INVALID_FILE_ATTRIBUTES) {
			// prefix does not exist, so try to create it
			if (!CreateDirectory(prefix.c_str(), nullptr)) {
				throw Win32_error("CreateDirectory", prefix, GetLastError());
			}
		}

		slash = path.find('/', slash + 1);
	}
}

int exit_status (int status)
{
	return status;
}

void	touch_file (const std::string& filename)
{
	HANDLE	fh = CreateFileA(filename.c_str(), FILE_WRITE_ATTRIBUTES, FILE_SHARE_READ, nullptr, OPEN_EXISTING, 0, nullptr);
	if (fh == INVALID_HANDLE_VALUE) {
		DWORD	error = GetLastError();
		if (error == ERROR_FILE_NOT_FOUND) {
			return;
		} else {
			throw Win32_error("CreateFileA", filename, error);
		}
	}
	SYSTEMTIME	system_time;
	GetSystemTime(&system_time);
	FILETIME	file_time;
	SystemTimeToFileTime(&system_time, &file_time);

	if (!SetFileTime(fh, nullptr, nullptr, &file_time)) {
		DWORD	error = GetLastError();
		CloseHandle(fh);
		throw Win32_error("SetFileTime", filename, error);
	}
	CloseHandle(fh);
}

void	remove_file (const std::string& filename)
{
	if (!DeleteFileA(filename.c_str())) {
		DWORD	error = GetLastError();
		if (error == ERROR_FILE_NOT_FOUND) {
			return;
		} else {
			throw Win32_error("DeleteFileA", filename, error);
		}
	}
}

static void	init_std_streams_platform ()
{
	_setmode(_fileno(stdin), _O_BINARY);
	_setmode(_fileno(stdout), _O_BINARY);
}

// Returns the SID of the user running git-crypt, in `buffer`.
static PSID get_current_user_sid (std::vector<unsigned char>& buffer)
{
	HANDLE		token;
	if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) {
		throw Win32_error("OpenProcessToken", "", GetLastError());
	}
	DWORD		len = 0;
	GetTokenInformation(token, TokenUser, nullptr, 0, &len);
	buffer.resize(len);
	if (len == 0 || !GetTokenInformation(token, TokenUser, buffer.data(), len, &len)) {
		const DWORD	error = GetLastError();
		CloseHandle(token);
		throw Win32_error("GetTokenInformation", "", error);
	}
	CloseHandle(token);
	return reinterpret_cast<TOKEN_USER*>(buffer.data())->User.Sid;
}

// Like Unix mode 0600: the file is owned by the current user, and its ACL has a single
// entry, granting the current user full control, and inherits nothing.
void create_protected_file (const char* path)
{
	std::vector<unsigned char>	user_buffer;
	PSID				user = get_current_user_sid(user_buffer);

	EXPLICIT_ACCESS_A		access;
	ZeroMemory(&access, sizeof(access));
	access.grfAccessPermissions = FILE_ALL_ACCESS;
	access.grfAccessMode = SET_ACCESS;
	access.grfInheritance = NO_INHERITANCE;
	access.Trustee.TrusteeForm = TRUSTEE_IS_SID;
	access.Trustee.TrusteeType = TRUSTEE_IS_USER;
	access.Trustee.ptstrName = reinterpret_cast<LPSTR>(user);

	PACL				acl = nullptr;
	const DWORD			acl_error = SetEntriesInAclA(1, &access, nullptr, &acl);
	if (acl_error != ERROR_SUCCESS) {
		throw Win32_error("SetEntriesInAcl", path, acl_error);
	}

	try {
		// A new file gets the protected ACL when it is created, so it is never readable by others...
		SECURITY_DESCRIPTOR	descriptor;
		if (!InitializeSecurityDescriptor(&descriptor, SECURITY_DESCRIPTOR_REVISION) ||
		    !SetSecurityDescriptorOwner(&descriptor, user, FALSE) ||
		    !SetSecurityDescriptorDacl(&descriptor, TRUE, acl, FALSE) ||
		    !SetSecurityDescriptorControl(&descriptor, SE_DACL_PROTECTED, SE_DACL_PROTECTED)) {
			throw Win32_error("InitializeSecurityDescriptor", path, GetLastError());
		}
		SECURITY_ATTRIBUTES	attributes;
		attributes.nLength = sizeof(attributes);
		attributes.lpSecurityDescriptor = &descriptor;
		attributes.bInheritHandle = FALSE;

		HANDLE			fh = CreateFileA(path, GENERIC_WRITE, 0, &attributes, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
		if (fh == INVALID_HANDLE_VALUE) {
			throw Win32_error("CreateFileA", path, GetLastError());
		}
		CloseHandle(fh);

		// ...unless the file system can't store ACLs at all (e.g. FAT).
		char			volume[MAX_PATH + 1];
		DWORD			file_system_flags = 0;
		if (!GetVolumePathNameA(path, volume, sizeof(volume)) ||
		    !GetVolumeInformationA(volume, nullptr, 0, nullptr, nullptr, &file_system_flags, nullptr, 0)) {
			throw Win32_error("GetVolumeInformationA", path, GetLastError());
		}
		if (!(file_system_flags & FILE_PERSISTENT_ACLS)) {
			std::clog << "Warning: " << path << ": the file system doesn't support restricting this file to the current user" << std::endl;
		} else {
			// An existing file keeps its ACL when opened, so set it (and the owner) either way.
			const DWORD	error = SetNamedSecurityInfoA(const_cast<char*>(path), SE_FILE_OBJECT,
			                                              OWNER_SECURITY_INFORMATION | DACL_SECURITY_INFORMATION | PROTECTED_DACL_SECURITY_INFORMATION,
			                                              user, nullptr, acl, nullptr);
			if (error != ERROR_SUCCESS) {
				throw Win32_error("SetNamedSecurityInfoA", path, error);
			}
		}
	} catch (...) {
		LocalFree(acl);
		throw;
	}
	LocalFree(acl);
}

void util_rename (const char* from, const char* to)
{
	// rename() fails on Windows if the target exists, and deleting the target first
	// would lose it if the rename then failed.  MoveFileEx replaces it in one step.
	if (!MoveFileExA(from, to, MOVEFILE_REPLACE_EXISTING)) {
		throw Win32_error("MoveFileExA", to, GetLastError());
	}
}

std::vector<std::string> get_directory_contents (const char* path)
{
	std::vector<std::string>	filenames;
	std::string			patt(path);
	if (!patt.empty() && patt[patt.size() - 1] != '/' && patt[patt.size() - 1] != '\\') {
		patt.push_back('\\');
	}
	patt.push_back('*');

	WIN32_FIND_DATAA		ffd;
	HANDLE				h = FindFirstFileA(patt.c_str(), &ffd);
	if (h == INVALID_HANDLE_VALUE) {
		throw Win32_error("FindFirstFileA", patt, GetLastError());
	}
	do {
		if (std::strcmp(ffd.cFileName, ".") != 0 && std::strcmp(ffd.cFileName, "..") != 0) {
			filenames.push_back(ffd.cFileName);
		}
	} while (FindNextFileA(h, &ffd) != 0);

	DWORD				err = GetLastError();
	if (err != ERROR_NO_MORE_FILES) {
		throw Win32_error("FileNextFileA", patt, err);
	}
	FindClose(h);

	std::sort(filenames.begin(), filenames.end());
	return filenames;
}
