type: Changed

**Faster Lex evaluation and zero-shell project automation**: upgraded to Formula `4c63a86`, replaced the VM's multi-level opcode dispatch with a flat dense jump-table switch, accelerated canonical output validation, formatting, and arena buffer reuse for large `.lex` declarations, and removed shell-outs from `lextool` by calling native `os.remove_tree` and `os.make_directory_all`.
