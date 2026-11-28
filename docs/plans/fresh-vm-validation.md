# Fresh-machine qualification

Status: NOT VERIFIED. No real update or installation has been run to verify
this coordinator. Use a disposable Omarchy Quattro VM, never the working host.

1. Snapshot the freshly installed VM. Publish the reviewed installer revisions
   before testing remote clones. Record Omarchy/package versions and, once
   acquired, Setupdots' and the five component repositories' commit IDs.
2. Prepare Git authentication/SSH host keys and the owner's documented
   non-interactive privileges. Do not put credentials, identity values, or
   private data in the repository or test evidence.
3. Clone Setupdots alone. From its directory in the VM's desktop terminal, run
   `./prepare-system.sh`. Confirm it invokes
   the supported updater, returns failures, and records a private log. Reboot
   when requested. A zero update exit alone must not override a reboot blocker.
4. Run `./install.sh --non-interactive --system-ready --initialize`.
   Confirm all five component repositories are automatically cloned and
   installed. Check owner preflights, installation order, owner logs, each
   doctor, and the final result. Confirm Jellyfish and gapless/borderless
   initialization.
5. Change the theme deliberately and rerun. Verify the later choice survives,
   owner configuration converges again, and no repository is pulled/reset.
6. Restore the VM snapshot for failures: deny required privileges, make a pinned
   source unavailable, introduce a conflicting checkout, and interrupt an owner.
   Each must end nonzero without waiting for input or claiming completion.
   Resolve the cause and rerun, checking that locks release and checks repeat.
7. Exercise pending package upgrades and reboot requirements in the VM. Confirm
   repository installers never run while these checks fail. Do not create fake
   package state on the host.
8. Run guided selection with the same repository choices and compare the owner
   execution plan. Only selection should prompt; OS preparation stays separate.
9. Run the macOS path separately on a disposable supported macOS environment.
   Confirm Linux-only repositories are neither cloned nor invoked and Homebrew
   failures propagate. Linux fixtures alone do not qualify real macOS behavior.
10. Record outcomes against the implementation brief's criteria. Keep logs
    local; review and redact any excerpt before sharing. Registration doctors
    prove registration only. Existing owner doctors do not prove the deferred
    font, Voyager, Git identity, personal-file, or bookmark workflows.
