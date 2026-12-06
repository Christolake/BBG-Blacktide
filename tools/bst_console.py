#!/usr/bin/env python3
"""Blacktide Security Console — intentionally offline; no network or telemetry."""
import tkinter as tk
from tkinter import filedialog, messagebox, simpledialog, ttk
from pathlib import Path
import os
import sys
from bst_console_core import (build_bundle, create_authority, encrypted_authority,
                              unlock_authority, create_recovery, recovery_state,
                              policy_version, read_text, write_bundle, anchors,
                              roster, GUILDS)

BG, PANEL, GOLD, TEXT, MUTED = "#121015", "#201b1c", "#d5b680", "#ece3d4", "#c3afa0"


class Console:
    def __init__(self, root):
        self.root = root
        root.title("Blacktide Security Console | Offline")
        root.geometry(f"{min(900, root.winfo_screenwidth()-40)}x{min(870, root.winfo_screenheight()-100)}")
        root.minsize(710, 480)
        root.configure(bg=BG)
        style = ttk.Style(root)
        style.theme_use("clam")
        style.configure(".", background=PANEL, foreground=TEXT, fieldbackground=BG)
        style.configure("TFrame", background=PANEL)
        style.configure("TLabel", background=PANEL, foreground=TEXT)
        style.configure("Title.TLabel", foreground=GOLD, font=("Georgia", 20, "bold"))
        style.configure("TButton", background="#48382c", foreground=TEXT, padding=9)
        style.map("TButton", background=[("active", "#67503a")])
        style.configure("TNotebook", background=BG, borderwidth=0)
        style.configure("TNotebook.Tab", padding=(15, 10))
        style.map("TNotebook.Tab", background=[("selected", "#48382c")], foreground=[("selected", GOLD)])
        head = ttk.Frame(root, padding=(20, 14))
        head.pack(fill="x", padx=12, pady=(12, 0))
        ttk.Label(head, text="BLACKTIDE  /  WAR COUNCIL", foreground=GOLD).pack(anchor="w")
        ttk.Label(head, text="Security Console", style="Title.TLabel").pack(anchor="w")
        ttk.Label(head, text="OFFLINE ONLY  •  No network, telemetry or saved legacy keys", foreground=MUTED).pack(anchor="w")
        self.tabs = ttk.Notebook(root)
        self.tabs.pack(fill="both", expand=True, padx=12, pady=12)
        self.company = self.scroll_tab("The Warchief's Seal")
        self.emergency = self.scroll_tab("The Last Oath")
        self.delegates = self.scroll_tab("Delegated authority")
        self.company_tab()
        self.recovery_tab()
        self.delegate_tab()

    def scroll_tab(self, name):
        page = ttk.Frame(self.tabs)
        self.tabs.add(page, text=name)
        canvas = tk.Canvas(page, bg=PANEL, highlightthickness=0)
        scrollbar = ttk.Scrollbar(page, orient="vertical", command=canvas.yview)
        canvas.configure(yscrollcommand=scrollbar.set)
        scrollbar.pack(side="right", fill="y")
        canvas.pack(side="left", fill="both", expand=True)
        content = ttk.Frame(canvas, padding=16)
        item = canvas.create_window((0, 0), window=content, anchor="nw")
        content.bind("<Configure>", lambda event: canvas.configure(scrollregion=canvas.bbox("all")))
        canvas.bind("<Configure>", lambda event: canvas.itemconfigure(item, width=event.width))
        return content

    def caption(self, parent, heading, message):
        ttk.Label(parent, text=heading, font=("Georgia", 15, "bold"), foreground=GOLD).pack(anchor="w")
        ttk.Label(parent, text=message, wraplength=650, justify="left").pack(anchor="w", pady=(4, 10))

    def file_row(self, parent, label, helptext):
        row = ttk.Frame(parent)
        row.pack(fill="x", pady=3)
        value = tk.StringVar()
        ttk.Label(row, text=label, width=22).pack(side="left")
        entry = ttk.Entry(row, textvariable=value, state="readonly")
        entry.pack(side="left", fill="x", expand=True)
        def select():
            path = filedialog.askopenfilename(parent=self.root, title=helptext,
                                               filetypes=[("Documents", "*.txt"), ("All files", "*")])
            if path:
                value.set(path)
        ttk.Button(row, text="Choose", command=select).pack(side="left", padx=4)
        ttk.Button(row, text="Clear", command=lambda: value.set("")).pack(side="left")
        return value

    def company_tab(self):
        p = self.company
        self.caption(p, "Seal the Company",
                     "For Blacktide GM / Rank 1. Paste the verified officer lists from The Company's Oath. "
                     "Review the names and one delegated signing authority per guild before sealing.")
        self.rosters = {}
        for guild, label in (("blacktide", "1. Blacktide"), ("tiderises", "2. The Tide Rises")):
            ttk.Label(p, text=label, foreground=GOLD).pack(anchor="w", pady=(6, 2))
            box = tk.Text(p, height=5, wrap="none", bg=BG, fg=TEXT, insertbackground=TEXT,
                          relief="flat", undo=False, exportselection=False)
            box.pack(fill="both", expand=True)
            self.rosters[guild] = box
        self.delegate_names, self.delegate_public = {}, {}
        for guild, label in (("blacktide", "Blacktide"), ("tiderises", "The Tide Rises")):
            row = ttk.Frame(p); row.pack(fill="x", pady=2)
            ttk.Label(row, text=label+" delegate", width=22).pack(side="left")
            v = tk.StringVar(); ttk.Entry(row, textvariable=v).pack(side="left", fill="x", expand=True)
            self.delegate_names[guild] = v
            self.delegate_public[guild] = self.file_row(p, "Public credential", "Choose the delegate's PUBLIC modulus file")
        self.previous = self.file_row(p, "Previous policy", "Choose the latest signed Company policy (renewals)")
        self.recovery = self.file_row(p, "Recovery document", "Choose the latest signed recovery document, if any")
        self.first = tk.BooleanVar()
        ttk.Checkbutton(p, variable=self.first,
                        text="This is the first policy of this authority generation (not a renewal).").pack(anchor="w", pady=5)
        ttk.Label(p, text="Company policy: 365 days. Officer lists: up to 90 days; renew in a guild when needed.",
                  foreground=MUTED, wraplength=640).pack(anchor="w")
        ttk.Button(p, text="Review and seal", command=self.guard(self.seal)).pack(pady=(8, 0), fill="x")

    def recovery_tab(self):
        p = self.emergency
        self.caption(p, "Emergency authority replacement",
                     "For the offline Backup custodian only. Generate a separate encrypted authority file, "
                     "store it in the secure vault, and authorize replacement only after leadership approval. "
                     "The Backup key never enters Warcraft.")
        ttk.Button(p, text="Generate encrypted new GM key", command=self.guard(self.generate)).pack(fill="x", pady=8)
        self.last_recovery = self.file_row(p, "Previous recovery", "Choose latest recovery if this is not the first")
        self.first_recovery = tk.BooleanVar()
        ttk.Checkbutton(p, variable=self.first_recovery,
                        text="I confirm this Company has never used recovery before.").pack(anchor="w")
        ttk.Label(p, text="Next: choose the new encrypted authority file, then enter the Backup key. "
                          "This produces a public recovery document; it does not activate or change the addon.",
                  wraplength=650).pack(anchor="w", pady=16)
        ttk.Button(p, text="Review emergency recovery", command=self.guard(self.recover)).pack(fill="x")

    def delegate_tab(self):
        self.caption(self.delegates, "Prepare a delegated signing credential",
                     "Each guild's nominated officer needs an independent credential. Generate it offline, "
                     "store the private exponent in a personal password vault, and send only the public file to Blacktide leadership. "
                     "Use the delegated key only in the addon renewal panel. Never use GM or Backup keys there.")
        ttk.Button(self.delegates, text="Generate delegated credential", command=self.guard(self.generate_delegate)).pack(fill="x", pady=12)

    def generate_delegate(self):
        if not messagebox.askyesno("Delegated authority", "Generate on a trusted offline computer. "
            "The private exponent is shown once. Keep it in your private password vault; only the public file may be shared.",
            parent=self.root, default="no"):
            return
        path = filedialog.asksaveasfilename(parent=self.root, title="Save PUBLIC delegate credential",
                                            defaultextension=".txt", filetypes=[("Public credential", "*.txt")])
        if not path:
            return
        if Path(path).exists():
            raise ValueError("Refusing overwrite.")
        key = create_authority()
        numbers = key.private_numbers()
        public, secret = f"{numbers.public_numbers.n:0512x}", f"{numbers.d:x}"
        key = numbers = None
        dlg = tk.Toplevel(self.root); dlg.title("Delegated private credential — keep private")
        dlg.transient(self.root); dlg.grab_set()
        ttk.Label(dlg, text="Copy the delegated private exponent to your private vault. "
                  "Keep your screen private. No key is written to disk.", wraplength=500).pack(padx=16,pady=12)
        field = ttk.Entry(dlg, width=65, show="*", exportselection=False)
        field.insert(0, secret); field.configure(state="readonly"); field.pack(padx=16)
        ttk.Button(dlg, text="Reveal / hide", command=lambda: field.configure(show="" if field.cget("show") else "*")).pack(pady=5)
        saved = tk.BooleanVar()
        ttk.Checkbutton(dlg, text="I stored the private credential safely.", variable=saved).pack(pady=6)
        confirmed = [False]
        def finish():
            if not saved.get():
                return
            confirmed[0]=True;dlg.destroy()
        ttk.Button(dlg, text="Save public file", command=finish).pack(pady=10)
        self.root.wait_window(dlg)
        # Clear only clipboard content we actually recognize; don't overwrite
        # unrelated user clipboard data.
        try:
            if self.root.clipboard_get()==secret: self.root.clipboard_clear()
        except tk.TclError:
            pass
        secret = None
        if confirmed[0]:
            with Path(path).open("x",encoding="utf-8") as stream: stream.write(public)
            messagebox.showinfo("Public credential saved", "Send only the public file to Blacktide leadership.", parent=self.root)

    def guard(self, fn):
        def run():
            try:
                fn()
            except (ValueError, OSError, KeyError):
                # No exception details: an invalid input may contain sensitive material.
                messagebox.showerror("Not completed",
                    "Check the selected documents, current authority, password, roster and output folder. "
                    "No credentials were written by the signer.", parent=self.root)
            except Exception:
                messagebox.showerror("Not completed", "The operation failed. No diagnostic details were recorded.",
                                     parent=self.root)
        return run

    def optional(self, value, limit):
        return read_text(value.get(), limit) if value.get() else None

    def choose_private(self, label, allow_file):
        if allow_file and messagebox.askyesno("Authority key", "Use an encrypted authority file?\nChoose No for the existing private key.",
                                              parent=self.root):
            return self.unlock()
        private = simpledialog.askstring(label, "Enter the existing private exponent. Never paste it into WoW.",
                                         show="*", parent=self.root)
        return (None, private) if private else (None, None)

    def unlock(self):
        path = filedialog.askopenfilename(parent=self.root, title="Choose encrypted authority file",
                                           filetypes=[("Encrypted key", "*.pem"), ("All files", "*")])
        if not path:
            return None, None
        password = simpledialog.askstring("Vault passphrase", "Unlock this authority file locally.",
                                          show="*", parent=self.root)
        return unlock_authority(path, password) if password else (None, None)

    def seal(self):
        previous = self.optional(self.previous, 26000)
        recovery = self.optional(self.recovery, 3000)
        if (previous is None) != self.first.get():
            raise ValueError("Select initial or latest policy, not both.")
        epoch, public = recovery_state(recovery)
        version = policy_version(previous, epoch, public)
        raw = {g: box.get("1.0", "end-1c") for g, box in self.rosters.items()}
        parsed = {g: roster(v, g) for g, v in raw.items()}
        delegates = {g:(self.delegate_names[g].get().strip(),
                         read_text(self.delegate_public[g].get(), 1024).strip()) for g in GUILDS}
        counts = [f"{g}: {len(t.splitlines())-1} officers; delegate: {delegates[g][0]}" for g, t in parsed.items()]
        if not messagebox.askyesno("Review Company seal",
            "\n".join(counts) + f"\n\nPolicy revision {version}. Confirm that both lists are from the current game roster, "
            "this is the latest authority generation and no newer policy has been issued.", parent=self.root):
            return
        parent = filedialog.askdirectory(parent=self.root, title="Choose a folder for PUBLIC documents")
        if not parent:
            return
        n, private = self.choose_private("Guild Master authority", True)
        if not private:
            return
        try:
            if n and n != public:
                raise ValueError("Incorrect authority.")
            version, docs = build_bundle(raw, private, delegations=delegates, previous_policy=previous, recovery=recovery)
        finally:
            private = None
        target = write_bundle(parent, f"Company-Seal-{version}", docs)
        messagebox.showinfo("Company seal ready", f"Public documents saved in:\n{target}\n\nImport policy first, then both officer lists in WoW. "
                            "Keep the latest documents for the next renewal.", parent=self.root)

    def generate(self):
        if not messagebox.askyesno("Generate independent authority",
            "This creates a new encrypted private key, not a recovery or change of authority. "
            "Save to a private secure vault, never the addon or a shared folder. Continue?", parent=self.root):
            return
        path = filedialog.asksaveasfilename(parent=self.root, title="Save encrypted private key in your vault",
                                            defaultextension=".pem", filetypes=[("Encrypted private key", "*.pem")])
        if not path:
            return
        destination = Path(path).resolve()
        source = Path(__file__).resolve().parents[1]
        if (destination.exists() or "addons" in (p.casefold() for p in destination.parts)
                or (not getattr(sys, "frozen", False) and source in destination.parents)):
            raise ValueError("Choose a new private vault file outside the addon and project.")
        path = str(destination)
        password = simpledialog.askstring("Vault passphrase", "Use a unique passphrase of 16 or more characters.",
                                          show="*", parent=self.root)
        if not password:
            return
        confirm = simpledialog.askstring("Confirm passphrase", "Enter the same passphrase again.", show="*", parent=self.root)
        if password != confirm:
            raise ValueError("Passphrases differ.")
        key = create_authority()
        try:
            encrypted = encrypted_authority(key, password)
        finally:
            password = confirm = key = None
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        try:
            with os.fdopen(fd, "wb") as stream:
                stream.write(encrypted)
        except Exception:
            Path(path).unlink(missing_ok=True)
            raise
        messagebox.showinfo("New encrypted authority", "Saved in your chosen vault. The key is NOT yet authorized. "
                            "Back up the encrypted file and store its passphrase separately.", parent=self.root)

    def recover(self):
        previous = self.optional(self.last_recovery, 3000)
        if (previous is None) != self.first_recovery.get():
            raise ValueError("Select previous recovery or first recovery.")
        epoch, _ = recovery_state(previous)
        if not messagebox.askyesno("Emergency confirmation",
            f"Prepare recovery generation {epoch+1}? Once accepted in-game, this invalidates the prior GM authority "
            "and signed Company documents. The new GM will need to sign a fresh policy and rosters. "
            "Proceed only if you are authorized and have the latest recovery document.", parent=self.root, default="no"):
            return
        parent = filedialog.askdirectory(parent=self.root, title="Choose a folder for PUBLIC recovery")
        if not parent:
            return
        n, private = self.unlock()
        if not private:
            return
        _, backup = self.choose_private("Offline Backup authority", False)
        if not backup:
            return
        try:
            epoch, docs = create_recovery(n, private, backup, previous)
        finally:
            private = backup = None
        target = write_bundle(parent, f"Company-Recovery-{epoch}", docs)
        messagebox.showinfo("Recovery document prepared", f"Public recovery saved in:\n{target}\n\nImport via /bt bst, then "
                            "issue a new Company seal using the replacement key and this recovery document. "
                            "Never share the Backup key.", parent=self.root)


def check_build():
    """Non-interactive startup check; no real private credentials or output."""
    from cryptography.hazmat.primitives.asymmetric import rsa
    from bst_console_core import modulus
    for name in ("Guild Master", "Backup (offline)"):
        modulus(anchors()[name])
    # Exercise the frozen cryptography backend using a disposable key.
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    assert key.key_size == 2048
    root = tk.Tk()
    try:
        root.withdraw()
        Console(root)
        root.update_idletasks()
    finally:
        root.destroy()


def main():
    if sys.argv[1:] == ["--check-build"]:
        check_build()
        return
    root = tk.Tk()
    root.withdraw()
    if not messagebox.askyesno("Blacktide Security Console",
        "Run only on a trusted OFFLINE computer. This tool never connects to the network. "
        "Do not use it while streaming or screen sharing. Continue?", parent=root, default="no"):
        root.destroy()
        return
    Console(root)
    root.deiconify()
    root.mainloop()


if __name__ == "__main__":
    main()
