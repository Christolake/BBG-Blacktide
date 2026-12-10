#!/usr/bin/env python3
"""Blacktide Security Console — intentionally offline; no network or telemetry."""
import tkinter as tk
from tkinter import filedialog, messagebox, simpledialog, ttk
from pathlib import Path
import os
import json
import sys
from bst_console_core import (build_bundle, create_authority, encrypted_authority,
                              unlock_authority, create_recovery, recovery_state,
                              policy_version, read_text, write_bundle, anchors,
                              roster, GUILDS, modulus)

from console_theme import (BG, PANEL, GOLD, TEXT, MUTED, FIELD, BORDER, BUTTON, HOVER,
                           RED, RED_TEXT, PLAQUE, apply_fonts, font_paths)


class Console:
    def __init__(self, root, practice_keys=None):
        self.root = root
        self.practice_keys = practice_keys
        root.title("BST | PRACTICE ONLY" if practice_keys else "BST | Offline")
        root.geometry(f"{min(900, root.winfo_screenwidth()-40)}x{min(870, root.winfo_screenheight()-100)}")
        root.minsize(710, 480)
        root.configure(bg=BG)
        icon_path = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent)) / "blacktide-console.png"
        self.icon = None
        if icon_path.is_file():
            self.icon = tk.PhotoImage(file=str(icon_path))
        elif not getattr(sys, "frozen", False):
            # Source launches use the same static transparent master as native builds.
            master = Path(__file__).resolve().with_name("blacktide-console-art.png")
            if master.is_file():
                self.icon = tk.PhotoImage(file=str(master)).subsample(4, 4)
        if self.icon is not None:
            try:
                root.iconphoto(True, self.icon)
            except tk.TclError:
                if sys.platform != "darwin":
                    raise  # macOS uses its native .app icon instead
        self.title_font, self.heading_font, self.body_font = apply_fonts(root)
        root.option_add("*Toplevel.background", PANEL)
        root.option_add("*Entry.background", FIELD)
        root.option_add("*Entry.foreground", TEXT)
        root.option_add("*Entry.insertBackground", TEXT)
        root.option_add("*Label.background", PANEL)
        root.option_add("*Label.foreground", TEXT)
        root.option_add("*Button.background", BUTTON)
        root.option_add("*Button.foreground", TEXT)
        style = ttk.Style(root)
        style.theme_use("clam")
        style.configure(".", background=PANEL, foreground=TEXT, fieldbackground=FIELD,
                        font=self.body_font, bordercolor=BORDER, lightcolor=BORDER, darkcolor=BORDER,
                        selectbackground=RED, selectforeground=GOLD, troughcolor=BG,
                        focuscolor=RED)
        style.configure("TFrame", background=PANEL)
        style.configure("Header.TFrame", background=PLAQUE)
        style.configure("Header.TLabel", background=PLAQUE, foreground=GOLD)
        style.configure("TLabel", background=PANEL, foreground=TEXT)
        style.configure("Title.TLabel", background=PLAQUE, foreground=GOLD, font=self.title_font)
        style.configure("TButton", background=BUTTON, foreground=TEXT, padding=8)
        style.map("TButton", background=[("pressed", RED), ("active", HOVER)])
        style.configure("Primary.TButton", background=RED, foreground=GOLD)
        style.map("Primary.TButton", background=[("pressed", "#8f1015"), ("active", "#c41d23")])
        style.configure("TEntry", fieldbackground=FIELD, foreground=TEXT, insertcolor=TEXT)
        style.map("TEntry", fieldbackground=[("readonly", FIELD), ("disabled", PANEL)])
        style.configure("TCombobox", fieldbackground=FIELD, background=BUTTON, arrowcolor=GOLD)
        style.map("TCombobox", fieldbackground=[("readonly", FIELD), ("disabled", PANEL)],
                  foreground=[("disabled", MUTED), ("readonly", TEXT)])
        for control in ("TCheckbutton", "TRadiobutton"):
            style.configure(control, indicatorbackground=FIELD, indicatorforeground=GOLD)
            style.map(control, indicatorbackground=[("selected", RED), ("!selected", FIELD)],
                      background=[("active", HOVER)])
        root.option_add("*TCombobox*Listbox.background", FIELD)
        root.option_add("*TCombobox*Listbox.foreground", TEXT)
        root.option_add("*TCombobox*Listbox.selectBackground", RED)
        root.option_add("*TCombobox*Listbox.selectForeground", GOLD)
        style.configure("TNotebook", background=BG, borderwidth=0)
        style.configure("TNotebook.Tab", padding=(15, 10), background=BG, foreground=MUTED,
                        font=self.heading_font[:1]+(11,"bold"))
        style.map("TNotebook.Tab", background=[("selected", RED), ("active", HOVER)],
                  foreground=[("selected", GOLD), ("active", TEXT)])
        head = ttk.Frame(root, padding=(20, 14), style="Header.TFrame")
        head.pack(fill="x", padx=12, pady=(12, 0))
        if self.icon:
            self.header_icon = self.icon.subsample(4, 4)
            ttk.Label(head, image=self.header_icon, style="Header.TLabel").pack(side="left", padx=(0, 12))
        heading = ttk.Frame(head, style="Header.TFrame")
        heading.pack(side="left", fill="x", expand=True)
        ttk.Label(heading, text="BLACKTIDE  /  WAR COUNCIL", style="Header.TLabel", font=self.heading_font[:1]+(11,"bold")).pack(anchor="w")
        ttk.Label(heading, text="BST", style="Title.TLabel").pack(anchor="w")
        ttk.Label(heading, text=("PRACTICE ONLY  •  Use fictional QA keys, never real keys." if practice_keys else "OFFLINE ONLY  •  Keep your private keys safe. Nothing is sent online."), style="Header.TLabel", foreground=(RED_TEXT if practice_keys else MUTED), wraplength=570).pack(anchor="w")
        self.tabs = ttk.Notebook(root)
        self.tabs.pack(fill="both", expand=True, padx=12, pady=12)
        self.company = self.scroll_tab("Set up / renew")
        self.emergency = self.scroll_tab("Emergency")
        self.delegates = self.scroll_tab("Create update key")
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
        ttk.Label(parent, text=heading, font=self.heading_font, foreground=GOLD).pack(anchor="w")
        label = ttk.Label(parent, text=message, wraplength=610, justify="left")
        label.pack(fill="x", anchor="w", pady=(4, 10))
        label.bind("<Configure>", lambda event: label.configure(wraplength=max(100, event.width - 8)))

    def section(self, parent, heading, message):
        ttk.Separator(parent).pack(fill="x", pady=(12, 7))
        self.caption(parent, heading, message)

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
        self.caption(p, "Set up or renew Company access",
                     "Blacktide GM / Rank 1 only. Follow the steps below. "
                     "Each guild master needs a separate update key. A second officer is optional.")
        self.section(p, "1. Paste both officer lists",
                     "In WoW, open Company Setup and click Copy officer list. Ask the other guild for its list too.")
        self.rosters = {}
        for guild, label in (("blacktide", "Blacktide officer list"), ("tiderises", "The Tide Rises officer list")):
            ttk.Label(p, text=label, foreground=GOLD).pack(anchor="w", pady=(6, 2))
            box = tk.Text(p, height=5, wrap="none", bg=FIELD, fg=TEXT, insertbackground=TEXT, selectbackground=RED, selectforeground=GOLD, font=self.body_font,
                          relief="flat", undo=False, exportselection=False)
            box.pack(fill="both", expand=True)
            self.rosters[guild] = box
        self.section(p, "2. Choose who can update each list",
                     "Choose Rank 0 or Rank 1 for Blacktide, Rank 0 for The Tide Rises. Generate or load the GM update key for each guild. Optionally choose one additional officer; use × for no additional delegate.")
        self.gm_public, self.gm_hint, self.gm_names = {}, {}, {}
        self.gm_choices, self.gm_options = {}, {}
        self.delegate_names, self.delegate_public = {}, {}
        self.delegate_choices, self.delegate_options, self.delegate_hint = {}, {}, {}
        for guild, label in (("blacktide", "Blacktide"), ("tiderises", "The Tide Rises")):
            ttk.Separator(p).pack(fill="x", pady=6)
            self.gm_names[guild] = ""
            self.gm_hint[guild] = ttk.Label(p, text=label+" GM: paste roster first", foreground=GOLD)
            self.gm_hint[guild].pack(anchor="w")
            self.gm_choices[guild] = ttk.Combobox(p, state="disabled")
            self.gm_choices[guild].pack(fill="x", pady=3)
            self.gm_choices[guild].bind("<<ComboboxSelected>>", lambda _, g=guild: self.select_gm(g))
            self.gm_public[guild] = self.file_row(p, "GM update public key", "Choose the existing GM update public file")
            ttk.Button(p, text="Generate "+label+" GM update key", command=self.guard(lambda g=guild: self.generate_gm_update(g))).pack(fill="x", pady=3)
            row = ttk.Frame(p); row.pack(fill="x", pady=2)
            ttk.Label(row, text="Optional officer", width=22).pack(side="left")
            self.delegate_names[guild] = tk.StringVar()
            picker = ttk.Combobox(row, state="disabled", values=())
            picker.set("Paste an officer list first")
            picker.pack(side="left", fill="x", expand=True)
            self.delegate_choices[guild] = picker
            self.delegate_options[guild] = {}
            picker.bind("<<ComboboxSelected>>", lambda _, g=guild: self.select_delegate(g))
            ttk.Button(row, text="×", width=3, command=lambda g=guild: self.clear_delegate(g)).pack(side="left", padx=(5, 0))
            hint = ttk.Label(p, text="Waiting for officer list", foreground=MUTED)
            hint.pack(anchor="w")
            self.delegate_hint[guild] = hint
            self.delegate_public[guild] = self.file_row(p, "Public key file", "Choose the public file made by this officer")
            box = self.rosters[guild]
            box.edit_modified(False)
            box.bind("<<Modified>>", lambda _, g=guild: self.roster_modified(g))
            self.update_delegate_choices(guild)
        self.section(p, "3. First setup or renewal?",
                     "For a renewal, choose the latest Company approval. Add a recovery file only if the GM key was replaced.")
        self.previous = self.file_row(p, "Last Company approval", "Choose the most recent Company approval file (renewals only)")
        self.recovery = self.file_row(p, "Last recovery file", "Choose the latest recovery file, only if used")
        self.first = tk.BooleanVar()
        ttk.Radiobutton(p, variable=self.first, value=True,
                        text="First setup with this GM key (no previous approval file)").pack(anchor="w", pady=3)
        ttk.Radiobutton(p, variable=self.first, value=False,
                        text="Renew existing approval (choose the last approval file above)").pack(anchor="w", pady=3)
        ttk.Label(p, text="Company approval: 1 year. Officer lists: up to 90 days. Officers can update their lists in WoW.",
                  foreground=MUTED, wraplength=640).pack(anchor="w")
        self.section(p, "4. Create the public files",
                     "Review the names, choose a save folder, then enter your GM key. Send only the three finished files to the officers.")
        ttk.Button(p, text="Review and create files", style="Primary.TButton", command=self.guard(self.seal)).pack(pady=(8, 0), fill="x")

    def clear_delegate(self, guild):
        self.delegate_names[guild].set("")
        self.delegate_public[guild].set("")
        picker = self.delegate_choices[guild]
        picker.set("No additional delegate")

    def select_delegate(self, guild):
        label = self.delegate_choices[guild].get()
        name = self.delegate_options[guild].get(label)
        if name is None:
            self.clear_delegate(guild)
            return
        if name != self.delegate_names[guild].get():
            self.delegate_public[guild].set("")
        self.delegate_names[guild].set(name)

    def roster_modified(self, guild):
        box = self.rosters[guild]
        if box.edit_modified():
            box.edit_modified(False)
            self.update_delegate_choices(guild)

    def select_gm(self, guild):
        name = self.gm_options[guild].get(self.gm_choices[guild].get())
        if name and name != self.gm_names[guild]:
            self.gm_names[guild] = name
            self.gm_public[guild].set("")
            if self.delegate_names[guild].get() == name:
                self.clear_delegate(guild)
        self.update_delegate_choices(guild)

    def update_delegate_choices(self, guild):
        picker = self.delegate_choices[guild]
        hint = self.delegate_hint[guild]
        raw = self.rosters[guild].get("1.0", "end-1c")
        master = ""
        gm_options = {}
        try:
            parsed = roster(raw, guild)
            rows = [line.split("|", 1) for line in parsed.splitlines()[1:]]
            master = next(name for rank, name in rows if rank=="0")
            gm_options = {f"{name}  (Rank {rank})": name for rank,name in rows if rank=="0" or (guild=="blacktide" and rank=="1")}
            chosen = self.gm_names[guild] if self.gm_names[guild] in gm_options.values() else master
            options = {f"{name}  (Rank {rank})": name
                       for rank, name in sorted(rows, key=lambda pair: (int(pair[0]), pair[1].casefold())) if rank!="0" and name!=chosen}
        except ValueError:
            options = {}
        chosen = self.gm_names[guild] if self.gm_names[guild] in gm_options.values() else master
        if self.gm_names[guild]!=chosen:
            self.gm_public[guild].set("")
        self.gm_names[guild]=chosen
        self.gm_options[guild]=gm_options
        self.gm_choices[guild].configure(values=tuple(gm_options), state="readonly" if gm_options else "disabled")
        self.gm_choices[guild].set(next((label for label,name in gm_options.items() if name==chosen), ""))
        self.gm_hint[guild].configure(text="Protected Rank 0: "+master if master else "Guild Master: paste a valid roster")
        self.delegate_options[guild] = options
        picker.configure(values=tuple(options), state="readonly" if options else "disabled")
        selected = self.delegate_names[guild].get()
        current = next((label for label, name in options.items() if name == selected), None)
        if current:
            picker.set(current)
        else:
            self.clear_delegate(guild)
        hint.configure(text=f"{len(options)} eligible officers — optional" if options else
                       ("Invalid list — copy the full list from WoW" if raw.strip() else "Waiting for officer list"))

    def recovery_tab(self):
        p = self.emergency
        self.caption(p, "Replace the GM key (emergency only)",
                     "For the person who holds the Backup key. Use only with leadership approval. "
                     "First make a new GM key and save it somewhere private. "
                     "The Backup key never enters Warcraft.")
        ttk.Button(p, text="1. Create new GM key", command=self.guard(self.generate)).pack(fill="x", pady=8)
        self.last_recovery = self.file_row(p, "Last recovery file", "Choose the most recent recovery file if one exists")
        self.first_recovery = tk.BooleanVar()
        ttk.Checkbutton(p, variable=self.first_recovery,
                        text="This is the first emergency recovery.").pack(anchor="w")
        ttk.Label(p, text="Next, open the new GM key file and enter the Backup key. "
                          "This creates a public file to add in WoW. Until it is added, nothing changes.",
                  wraplength=650).pack(anchor="w", pady=16)
        ttk.Button(p, text="2. Review and create recovery file", style="Primary.TButton", command=self.guard(self.recover)).pack(fill="x")

    def delegate_tab(self):
        self.caption(self.delegates, "Make an officer-list update key",
                     "The GM has a separate update key for each guild. An optional additional officer can create a key here. "
                     "Save the private key in your password manager. Send only the public file to Blacktide leadership. "
                     "Use the private update key in WoW under Officer List & Renewal. Never enter your GM, Officer or Backup key there.")
        ttk.Button(self.delegates, text="Create officer-list update key", style="Primary.TButton", command=self.guard(self.generate_delegate)).pack(fill="x", pady=12)

    def generate_gm_update(self, guild):
        self.update_delegate_choices(guild)
        if not self.gm_names[guild]:
            raise ValueError("Paste a valid roster first.")
        path = self.generate_delegate(label=guild+" GM — "+self.gm_names[guild])
        if path:
            self.gm_public[guild].set(path)

    def generate_delegate(self, label="Officer update key"):
        if not messagebox.askyesno("Create update key", "Generate on a trusted offline computer. "
            "You will see your private update key once. Save it in your password manager. Share only the public file.",
            parent=self.root, default="no"):
            return
        path = filedialog.asksaveasfilename(parent=self.root, title="Save public key file (safe to share)",
                                            defaultextension=".txt", filetypes=[("Public key file", "*.txt")])
        if not path:
            return
        if Path(path).exists():
            raise ValueError("Refusing overwrite.")
        key = create_authority()
        numbers = key.private_numbers()
        public, secret = f"{numbers.public_numbers.n:0512x}", f"{numbers.d:x}"
        key = numbers = None
        dlg = tk.Toplevel(self.root, bg=PANEL); dlg.title(label+" — keep private")
        dlg.transient(self.root); dlg.grab_set()
        ttk.Label(dlg, text="Copy this private update key to your password manager. "
                  "Keep your screen private. No key is written to disk.", wraplength=500).pack(padx=16,pady=12)
        field = ttk.Entry(dlg, width=65, show="*", exportselection=False)
        field.insert(0, secret); field.configure(state="readonly"); field.pack(padx=16)
        ttk.Button(dlg, text="Reveal / hide", command=lambda: field.configure(show="" if field.cget("show") else "*")).pack(pady=5)
        saved = tk.BooleanVar()
        ttk.Checkbutton(dlg, text="I saved my private update key safely.", variable=saved).pack(pady=6)
        confirmed = [False]
        def finish():
            if not saved.get():
                return
            confirmed[0]=True;dlg.destroy()
        ttk.Button(dlg, text="Save public file", style="Primary.TButton", command=finish).pack(pady=10)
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
            messagebox.showinfo("Public key file saved", "Keep your private key safe. Only the public file may be shared.", parent=self.root)
            return path

    def guard(self, fn):
        def run():
            try:
                fn()
            except (ValueError, OSError, KeyError):
                # No exception details: an invalid input may contain sensitive material.
                messagebox.showerror("Not completed",
                    "Check your files, key, officer names and save folder. "
                    "Make sure you selected the correct files for this step.", parent=self.root)
            except Exception:
                messagebox.showerror("Not completed", "Something went wrong. No private details were recorded.",
                                     parent=self.root)
        return run

    def optional(self, value, limit):
        return read_text(value.get(), limit) if value.get() else None

    def choose_private(self, label, allow_file):
        if allow_file:
            answer = messagebox.askyesnocancel("How do you store your GM key?",
                "Yes: open an encrypted GM key file.\nNo: enter your existing key as text.\nCancel: stop without creating files.",
                parent=self.root)
            if answer is None:
                return None, None
            if answer:
                return self.unlock()
        private = simpledialog.askstring(label, "Enter your existing private key. Never paste the GM or Backup key into WoW.",
                                         show="*", parent=self.root)
        return (None, private) if private else (None, None)

    def unlock(self):
        path = filedialog.askopenfilename(parent=self.root, title="Open your encrypted GM key file",
                                           filetypes=[("Encrypted key", "*.pem"), ("All files", "*")])
        if not path:
            return None, None
        password = simpledialog.askstring("Key file password", "Enter the password you chose when you saved the key file.",
                                          show="*", parent=self.root)
        return unlock_authority(path, password) if password else (None, None)

    def seal(self):
        previous = self.optional(self.previous, 26000)
        recovery = self.optional(self.recovery, 3000)
        if (previous is None) != self.first.get():
            messagebox.showerror("Step 3: First setup or renewal?",
                "For a renewal, choose the last approval file. For a first setup, clear that file and select First setup.",
                parent=self.root)
            return
        try:
            epoch, public = recovery_state(recovery, keys=self.practice_keys)
            version = policy_version(previous, epoch, public)
        except (ValueError, OSError, KeyError):
            messagebox.showerror("Step 3: Check your files",
                "The approval or recovery file is not valid for the current GM key. Ask Blacktide leadership for the latest files.",
                parent=self.root)
            return
        raw = {g: box.get("1.0", "end-1c") for g, box in self.rosters.items()}
        parsed, delegates, gm_updates, gm_signers = {}, {}, {}, {}
        for g in GUILDS:
            label = "Blacktide" if g == "blacktide" else "The Tide Rises"
            try:
                parsed[g] = roster(raw[g], g)
            except ValueError:
                messagebox.showerror("Step 1: Check " + label,
                    "Copy the entire current officer list from WoW, including its first line.", parent=self.root)
                return
            try:
                from bst_console_core import modulus
                gm_updates[g] = modulus(read_text(self.gm_public[g].get(), 1024))
                gm_signers[g] = self.gm_names[g]
                name = self.delegate_names[g].get().strip()
                if name:
                    if name not in [line.partition("|")[2] for line in parsed[g].splitlines()[1:] if not line.startswith("0|")]:
                        raise ValueError("Officer not listed.")
                    delegates[g] = (name, modulus(read_text(self.delegate_public[g].get(), 1024)))
                elif self.delegate_public[g].get():
                    raise ValueError("Clear unused optional key.")
            except (ValueError, OSError):
                messagebox.showerror("Step 2: Check " + label,
                    "Select or generate the GM update public key. An additional officer and their public key are optional.",
                    parent=self.root)
                return
        counts = [f"{g}: {len(t.splitlines())-1} officers; GM update signer {gm_signers[g]}; additional delegate: {delegates[g][0] if g in delegates else 'None'}" for g,t in parsed.items()]
        if not messagebox.askyesno("Review before creating files",
            "\n".join(counts) + f"\n\nUpdate number {version}. Are these the latest officer lists? "
            "Confirm that you are using the current GM key and latest approval file.", parent=self.root):
            return
        parent = filedialog.askdirectory(parent=self.root, title="Choose where to save the three public files")
        if not parent:
            return
        n, private = self.choose_private("GM key", True)
        if not private:
            return
        try:
            if n and n != public:
                raise ValueError("Incorrect authority.")
            version, docs = build_bundle(raw, private, delegations=delegates, gm_updates=gm_updates, gm_signers=gm_signers, previous_policy=previous, recovery=recovery, keys=self.practice_keys)
        finally:
            private = None
        target = write_bundle(parent, f"Company-Seal-{version}", docs)
        messagebox.showinfo("Files ready", f"Public files saved in:\n{target}\n\nIn WoW, use the setup guide. Add file 01 first, then 02 and 03. "
                            "Keep these files for the next renewal.", parent=self.root)

    def generate(self):
        if not messagebox.askyesno("Create a replacement GM key",
            "This makes a new private key. It does not replace the old key yet. "
            "Save it somewhere private, never in the addon or a shared folder. Continue?", parent=self.root):
            return
        path = filedialog.asksaveasfilename(parent=self.root, title="Save new GM key in a private folder",
                                            defaultextension=".pem", filetypes=[("Encrypted private key", "*.pem")])
        if not path:
            return
        destination = Path(path).resolve()
        source = Path(__file__).resolve().parents[1]
        if (destination.exists() or "addons" in (p.casefold() for p in destination.parts)
                or (not getattr(sys, "frozen", False) and source in destination.parents)):
            raise ValueError("Choose a new private vault file outside the addon and project.")
        path = str(destination)
        password = simpledialog.askstring("Key file password", "Use a unique passphrase of 16 or more characters.",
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
        messagebox.showinfo("New GM key saved", "Saved. This key is not active yet. "
                            "Keep a backup of the encrypted file and keep its password separately.", parent=self.root)

    def recover(self):
        previous = self.optional(self.last_recovery, 3000)
        if (previous is None) != self.first_recovery.get():
            raise ValueError("Select previous recovery or first recovery.")
        epoch, _ = recovery_state(previous, keys=self.practice_keys)
        if not messagebox.askyesno("Review emergency recovery",
            f"Create recovery file {epoch+1}? When added in WoW, the old GM key stops working "
            "and the old approval and lists become invalid. Create new files with the new GM key. "
            "Continue only with leadership approval and the latest recovery file.", parent=self.root, default="no"):
            return
        parent = filedialog.askdirectory(parent=self.root, title="Choose where to save the public recovery file")
        if not parent:
            return
        n, private = self.unlock()
        if not private:
            return
        _, backup = self.choose_private("Backup key", False)
        if not backup:
            return
        try:
            epoch, docs = create_recovery(n, private, backup, previous, keys=self.practice_keys)
        finally:
            private = backup = None
        target = write_bundle(parent, f"Company-Recovery-{epoch}", docs)
        messagebox.showinfo("Last recovery file prepared", f"Public recovery file saved in:\n{target}\n\nImport via /bt bst, then "
                            "use Set up / renew to create new approval files with the new GM key and this recovery file. "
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
        app = Console(root)
        if getattr(sys, "frozen", False) and app.icon is None:
            raise RuntimeError("Bundled Blacktide icon missing")
        if getattr(sys, "frozen", False) and not all(p.is_file() for p in font_paths()):
            raise RuntimeError("Bundled Blacktide fonts missing")
        if getattr(sys, "frozen", False) and (app.title_font[0].casefold() != "cinzel" or app.body_font[0].casefold() != "eb garamond"):
            raise RuntimeError("Bundled Blacktide fonts failed to load")
        root.update_idletasks()
    finally:
        root.destroy()


def load_practice_keys(path):
    raw = json.loads(read_text(path, 4096))
    if not isinstance(raw, dict) or raw.get("purpose") != "Blacktide fictional practice only":
        raise ValueError("Choose the QA public anchors file.")
    supplied = raw.get("keys")
    if not isinstance(supplied, dict) or set(supplied) != {"Guild Master", "Backup (offline)"}:
        raise ValueError("Invalid QA anchors.")
    keys = {k: modulus(v) for k, v in supplied.items()}
    if len(set(keys.values())) != 2 or set(keys.values()) & set(anchors().values()):
        raise ValueError("Practice must use unrelated disposable keys.")
    return keys


def launch_mode(args, frozen, allow_frozen_real=False):
    """QA builds cannot enter real-key mode, even via command-line switches."""
    if args == ["--check-build"]:
        return "check"
    if args == ["--practice"] or (frozen and not allow_frozen_real and not args):
        return "practice"
    if not args:
        return "real"
    return "invalid"


def main(*, allow_frozen_real=False):
    mode = launch_mode(sys.argv[1:], getattr(sys, "frozen", False), allow_frozen_real)
    if mode == "check":
        check_build()
        return
    root = tk.Tk()
    root.withdraw()
    practice_keys = None
    if mode == "practice":
        path = filedialog.askopenfilename(parent=root, title="Choose QA-public-anchors.json",
                                           filetypes=[("QA public anchors", "*.json")])
        if not path:
            root.destroy()
            return
        try:
            practice_keys = load_practice_keys(path)
        except (ValueError, OSError, TypeError, AttributeError):
            messagebox.showerror("Practice not started", "Choose the fictional QA public anchors from your test kit.", parent=root)
            root.destroy()
            return
    elif mode != "real":
        root.destroy()
        return
    if not practice_keys and not messagebox.askyesno("BST",
        "Use a trusted computer with the internet disconnected. Console works offline. "
        "Do not use it while streaming or screen sharing. Continue?", parent=root, default="no"):
        root.destroy()
        return
    Console(root, practice_keys)
    root.deiconify()
    root.mainloop()


if __name__ == "__main__":
    main()
