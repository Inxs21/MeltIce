# Luau Gotchas (verified)
Links: [[Roblox GUI Patterns]] · [[Testing in Studio Playtests]]

- `local function f` defined after `M.f = f` → the field is nil. Define first.
- Module-level `WaitForChild("PlayerGui")` at require time can block the controller chain → resolve lazily.
- UIGridLayout / UIListLayout have no `Enabled`; swap `.Parent` instead.
- Read the actual field names in config tables before scripting against them (`weightMin`, not `minWeight`).
- `CFrame.lookAt(a, b)` points −Z at b. Models built facing +Z will walk backwards unless you look at `a − dir`.
- `string.find(s, pat, 1, true)` for literal search; gsub patterns break on special characters.
- Studio session lock: a jobId like `"studio-" .. os.time()` changes every run and locks you out of your own profile — use a stable Studio identity.
