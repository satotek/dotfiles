## Cua Driver (Windows)

- Use the `cua-driver` skill only for tasks that need a real GUI app. Prefer a
  shell, file or API route when one can do the job.
- The daemon is not autostarted, because it keeps about 150 MB after use. If
  `cua-driver status` says it is not running, start it in the background:
  `Start-Process cua-driver -ArgumentList serve -WindowStyle Hidden`.
- When the GUI work is done or has failed, run `end_session` for your own
  session, then check `cua-driver sessions list`. If no other session is live,
  run `cua-driver stop`. This overrides the skill's advice to leave the daemon
  running; never stop it while another session is live.
- Do not run `cua-driver autostart enable` or `cua-driver connect`, and do not
  register it as an MCP server, unless the user asks.
