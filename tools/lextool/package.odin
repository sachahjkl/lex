// Release archive packager: builds optimized `lex` / `lex.exe`, creates latest
// and versioned archives (.tar.gz on Linux, .zip on Windows) with README.md and
// LICENSE, and writes matching .sha256 checksum files into build/dist/.
package lextool

import "core:crypto/hash"
import "core:fmt"
import "core:os"
import "core:strings"

LEX_RELEASE_VERSION :: "0.1.0"
DIST_DIR :: "build/dist"
STAGE_DIR :: "build/dist_stage"

package_release :: proc() -> bool {
	if os.exists(DIST_DIR) {
		if err := os.remove_all(DIST_DIR); err != nil {
			fmt.eprintfln("lextool: cannot clean %s: %v", DIST_DIR, err)
			return false
		}
	}
	if os.exists(STAGE_DIR) {
		if err := os.remove_all(STAGE_DIR); err != nil {
			fmt.eprintfln("lextool: cannot clean %s: %v", STAGE_DIR, err)
			return false
		}
	}
	if err := os.make_directory_all(DIST_DIR); err != nil && err != .Exist {
		fmt.eprintfln("lextool: cannot create %s: %v", DIST_DIR, err)
		return false
	}
	if err := os.make_directory_all(STAGE_DIR); err != nil && err != .Exist {
		fmt.eprintfln("lextool: cannot create %s: %v", STAGE_DIR, err)
		return false
	}
	defer os.remove_all(STAGE_DIR)

	bin_name := ODIN_OS == .Windows ? "lex.exe" : "lex"
	staged_bin := fmt.tprintf("%s/%s", STAGE_DIR, bin_name)
	fmt.printfln("lextool: building release %s", staged_bin)
	run_cmd({"odin", "build", "src/cli", "-collection:lex=src", "-o:speed", fmt.tprintf("-out:%s", staged_bin)}) or_return

	site_copy_raw("README.md", fmt.tprintf("%s/README.md", STAGE_DIR)) or_return
	site_copy_raw("LICENSE", fmt.tprintf("%s/LICENSE", STAGE_DIR)) or_return

	when ODIN_OS == .Windows {
		latest_name := "lex-windows-x64.zip"
		versioned_name := fmt.tprintf("lex-%s-windows-x64.zip", LEX_RELEASE_VERSION)
		latest_path := fmt.tprintf("%s/%s", DIST_DIR, latest_name)
		versioned_path := fmt.tprintf("%s/%s", DIST_DIR, versioned_name)
		// Use PowerShell Compress-Archive so Git's GNU tar on PATH cannot hijack ZIP creation.
		ps_cmd := fmt.tprintf("Compress-Archive -Force -Path '%s/*' -DestinationPath '%s'", STAGE_DIR, latest_path)
		run_cmd({"powershell", "-NoProfile", "-Command", ps_cmd}) or_return
	} else {
		latest_name := "lex-linux-x64.tar.gz"
		versioned_name := fmt.tprintf("lex-%s-linux-x64.tar.gz", LEX_RELEASE_VERSION)
		latest_path := fmt.tprintf("%s/%s", DIST_DIR, latest_name)
		versioned_path := fmt.tprintf("%s/%s", DIST_DIR, versioned_name)
		run_cmd({"tar", "-czf", latest_path, "-C", STAGE_DIR, bin_name, "README.md", "LICENSE"}) or_return
	}

	site_copy_raw(latest_path, versioned_path) or_return
	write_sha256_file(latest_path, latest_name) or_return
	write_sha256_file(versioned_path, versioned_name) or_return

	fmt.printfln("lextool: packaged %s and %s in %s", latest_name, versioned_name, DIST_DIR)
	return true
}

@(private = "file")
write_sha256_file :: proc(archive_path, archive_name: string) -> bool {
	raw, err := os.read_entire_file(archive_path, context.allocator)
	if err != nil {
		fmt.eprintfln("lextool: cannot read %s for sha256: %v", archive_path, err)
		return false
	}
	defer delete(raw)

	digest := hash.hash_bytes(.SHA256, raw)
	defer delete(digest)

	HEX :: "0123456789abcdef"
	hex := HEX
	b := strings.builder_make(context.temp_allocator)
	for byte_val in digest {
		strings.write_byte(&b, hex[byte_val >> 4])
		strings.write_byte(&b, hex[byte_val & 0x0F])
	}
	fmt.sbprintf(&b, "  %s\n", archive_name)

	sha_path := fmt.tprintf("%s.sha256", archive_path)
	if write_err := os.write_entire_file(sha_path, transmute([]u8)strings.to_string(b)); write_err != nil {
		fmt.eprintfln("lextool: cannot write %s: %v", sha_path, write_err)
		return false
	}
	return true
}
