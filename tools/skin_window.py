#!/usr/bin/env python3
"""The skin workbench window: list the surfaces, choose a recipe, edit and save prompts (#2199, SKN-4, SKN-5).

Part 1 of the owner's request #2180: one window on his PC instead of typed commands.
Part 2 (#2200): Run makes the chosen surface (or every slot) through skin_workbench.py's
own main(), off the window's thread, and shows each new picture. Part 3 (#2201):
Preview and Push start tools/skin_preview.ps1 and tools/push_skin.ps1 with the model's
arguments, also off the window's thread, and show the script's result line.

Only drawing lives here; reading and writing prompts and recipes, listing slots and
images and checking a pack name are in tools/skin_window_model.py, which CI tests.
tkinter is imported only when the window opens, so importing this file, or the model,
works on a machine without tkinter. Standard library only (Python's own tkinter).
Start it by double-clicking tools\\skin_window.cmd, or: python3 tools/skin_window.py
"""

import os
import queue
import sys
import threading

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import skin_window_model as model  # noqa: E402

THUMB_PX = 48


class SkinWindow:
	def __init__(self):
		import tkinter
		from tkinter import ttk
		self.tk = tkinter
		self.root = tkinter.Tk()
		self.root.title("Meltdown skin workbench")
		self.root.geometry("1100x700")
		self.targets = model.slot_targets()
		self.thumbs = {}
		self.slot = ""
		try:
			self.folder = model.out_dir()
		except model.WindowError as error:
			self.folder = os.path.expanduser("~/skins")
			self.status_text = str(error)
		self.pack = tkinter.StringVar(value="my_pack")
		self.recipe = tkinter.StringVar(value=model.NO_RECIPE)
		self.status = tkinter.StringVar(value="Choose a surface on the left.")

		top = ttk.Frame(self.root, padding=6)
		top.pack(side="top", fill="x")
		ttk.Label(top, text="Pack name").pack(side="left")
		pack_box = ttk.Entry(top, textvariable=self.pack, width=24)
		pack_box.pack(side="left", padx=(4, 16))
		pack_box.bind("<FocusOut>", lambda _event: self.refresh_images())
		pack_box.bind("<Return>", lambda _event: self.refresh_images())
		ttk.Label(top, text="Recipe").pack(side="left")
		chooser = ttk.Combobox(top, textvariable=self.recipe, values=model.recipe_choices(), state="readonly", width=20)
		chooser.pack(side="left", padx=4)
		chooser.bind("<<ComboboxSelected>>", lambda _event: self.on_recipe())
		ttk.Label(top, text="Images in %s" % self.folder).pack(side="left", padx=16)

		ttk.Label(self.root, textvariable=self.status, anchor="w", padding=6, relief="sunken").pack(side="bottom", fill="x")

		body = ttk.PanedWindow(self.root, orient="horizontal")
		body.pack(side="top", fill="both", expand=True)
		self.slots = ttk.Treeview(body, show="tree", selectmode="browse")
		ttk.Style(self.root).configure("Treeview", rowheight=THUMB_PX + 4)
		for slot in self.targets:
			self.slots.insert("", "end", iid=slot, text="  " + slot)
		self.slots.bind("<<TreeviewSelect>>", lambda _event: self.on_slot())
		body.add(self.slots, weight=1)

		right = ttk.Frame(body, padding=6)
		body.add(right, weight=3)
		self.picture = ttk.Label(right)
		self.picture.pack(side="top", anchor="w")
		self.prompt_box = self.edit_box(right, "Prompt (the \"## Prompt\" block of the slot's prompt file)", 5)
		self.shared_box = self.edit_box(right, "Recipe's shared words (every slot)", 3)
		self.words_box = self.edit_box(right, "Recipe's words for this slot", 3)
		buttons = ttk.Frame(right)
		buttons.pack(side="top", fill="x", pady=6)
		self.push_button = ttk.Button(buttons, text="Push to headset", command=lambda: self.on_ship(True))
		self.push_button.pack(side="right")
		self.preview_button = ttk.Button(buttons, text="Preview", command=lambda: self.on_ship(False))
		self.preview_button.pack(side="right", padx=4)
		ttk.Button(buttons, text="Save", command=self.on_save).pack(side="right", padx=(4, 16))
		self.run_all_button = ttk.Button(buttons, text="Run every slot", command=lambda: self.on_run(True))
		self.run_all_button.pack(side="right", padx=4)
		self.run_button = ttk.Button(buttons, text="Run", command=lambda: self.on_run(False), default="active")
		self.run_button.pack(side="right", padx=4)
		self.lines = queue.Queue()
		self.running = False
		self.refresh_images()
		if hasattr(self, "status_text"):
			self.status.set(self.status_text)

	def edit_box(self, parent, label, lines):
		self.tk.Label(parent, text=label, anchor="w").pack(side="top", fill="x", pady=(8, 0))
		box = self.tk.Text(parent, height=lines, wrap="word", undo=True)
		box.pack(side="top", fill="x")
		return box

	def set_box(self, box, text, enabled=True):
		box.configure(state="normal")
		box.delete("1.0", "end")
		box.insert("1.0", text)
		box.configure(state="normal" if enabled else "disabled")

	def refresh_images(self):
		pack = self.pack.get().strip()
		problem = model.pack_name_problem(pack)
		if problem:
			self.status.set(problem)
		images = model.slot_images(pack, self.folder, self.targets)
		self.thumbs = {}
		for slot in self.targets:
			image = ""
			if slot in images:
				try:
					full = self.tk.PhotoImage(file=images[slot])
					step = max(1, full.width() // THUMB_PX)
					self.thumbs[slot] = (full, full.subsample(step, step))
					image = self.thumbs[slot][1]
				except self.tk.TclError:
					pass
			self.slots.item(slot, image=image)
		self.show_picture()

	def show_picture(self):
		pair = self.thumbs.get(self.slot)
		if not pair:
			self.picture.configure(image="", text="No picture yet for this slot in this pack.")
			return
		full = pair[0]
		step = max(1, full.width() // 256)
		self.big = full.subsample(step, step)
		self.picture.configure(image=self.big, text="")

	def on_slot(self):
		chosen = self.slots.selection()
		if not chosen:
			return
		self.slot = chosen[0]
		try:
			prompt, _negative = model.read_slot_prompt(self.slot)
			self.set_box(self.prompt_box, prompt)
			self.status.set("%s: edit, then Save." % self.slot)
		except model.WindowError as error:
			self.set_box(self.prompt_box, "", False)
			self.status.set(str(error))
		self.on_recipe()
		self.show_picture()

	def on_recipe(self):
		recipe = self.recipe.get()
		enabled = recipe != model.NO_RECIPE and bool(self.slot)
		try:
			shared, words = model.recipe_words(recipe, self.slot) if enabled else ("", "")
		except model.WindowError as error:
			shared, words, enabled = "", "", False
			self.status.set(str(error))
		self.set_box(self.shared_box, shared, enabled)
		self.set_box(self.words_box, words, enabled)

	def on_save(self):
		if not self.slot:
			self.status.set("Choose a surface first.")
			return
		try:
			lines = model.save_slot(self.slot, self.prompt_box.get("1.0", "end"), self.recipe.get(),
				self.shared_box.get("1.0", "end"), self.words_box.get("1.0", "end"))
			self.status.set("; ".join(lines))
		except model.WindowError as error:
			self.status.set(str(error))

	def on_run(self, every_slot):
		if self.running:
			return
		if not every_slot and not self.slot:
			self.status.set("Choose a surface first, or Run every slot.")
			return
		argv = model.run_argv(self.pack.get().strip(), self.recipe.get(), "" if every_slot else self.slot)
		self.set_running(True)
		self.status.set("Starting %s ..." % ("every slot" if every_slot else self.slot))
		# Off the window's thread, so the window keeps answering while ComfyUI works.
		threading.Thread(target=self.run_in_background, args=(argv,), daemon=True).start()
		self.root.after(100, self.drain)

	def set_running(self, running):
		self.running = running
		for button in (self.run_button, self.run_all_button, self.preview_button, self.push_button):
			button.state(["disabled" if running else "!disabled"])

	def on_ship(self, push):
		"""Preview on the PC, or Push to the headset: the same script and arguments docs/skins.md types."""
		if self.running:
			return
		pack = model.ship_pack(self.pack.get().strip(), self.recipe.get())
		problem = model.pack_name_problem(pack)
		if problem:
			self.status.set(problem)
			return
		argv = (model.push_argv if push else model.preview_argv)(pack, self.folder)
		self.set_running(True)
		self.status.set("%s: %s" % ("Pushing" if push else "Preview open (close it to come back)", model.display_command(argv)))
		threading.Thread(target=self.ship_in_background, args=(argv, push), daemon=True).start()
		self.root.after(100, self.drain)

	def ship_in_background(self, argv, push):
		code, line = model.run_command(argv, ok_prefix="Pushed" if push else "")
		if code == 0 and not push:
			line = "Preview closed."
		self.lines.put(("shipped", (code, line)))

	def run_in_background(self, argv):
		code, problem = model.run_slots(argv, lambda line: self.lines.put(("line", line)))
		self.lines.put(("done", (code, problem)))

	def drain(self):
		"""Shows what the run said since the last look; tkinter is only touched here, on its own thread."""
		while True:
			try:
				kind, value = self.lines.get_nowait()
			except queue.Empty:
				self.root.after(100, self.drain)
				return
			if kind == "line":
				progress = model.progress_status(value)
				if progress:
					self.status.set(progress)
				if model.saved_slot(value):
					self.refresh_images()
				continue
			self.set_running(False)
			if kind == "shipped":
				self.status.set(value[1])
				return
			code, problem = value
			self.refresh_images()
			self.status.set(problem if code else "Done: the pack is in %s." % self.folder)
			return


def main():
	try:
		window = SkinWindow()
	except ImportError:
		print("This Python has no tkinter; install Python 3 from python.org, which includes it.")
		return 1
	window.root.mainloop()
	return 0


if __name__ == "__main__":
	sys.exit(main())
