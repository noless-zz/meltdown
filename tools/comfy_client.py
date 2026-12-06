"""Talks to a ComfyUI running on this PC over its local HTTP API (#1866, SKN-5).

Used by tools/skin_workbench.py. Standard library only. It speaks only to the
address in tools/skin_workbench.json (Comfy Desktop on the owner's PC); it needs
no account and no key, and never asks for one (DEV-10).

Every way the server can let a run down ends in a WorkbenchError whose text is
one plain sentence, so the workbench can print it and stop.
"""

import json
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid


class WorkbenchError(Exception):
	"""A failure the developer can act on, worded for them."""


class Comfy:
	def __init__(self, server, setting_name, timeout_s=600.0, poll_s=0.5):
		self.server = server.rstrip("/")
		self.setting_name = setting_name
		self.timeout_s = float(timeout_s)
		self.poll_s = float(poll_s)
		self.client_id = uuid.uuid4().hex

	def _open(self, path, data=None, headers=None, wait=30.0):
		request = urllib.request.Request(self.server + path, data=data, headers=headers or {})
		try:
			with urllib.request.urlopen(request, timeout=wait) as response:
				return response.read()
		except urllib.error.HTTPError as error:
			# A refused prompt comes back as 400 with the reason in the body.
			raise _HttpRefused(error.code, error.read()) from error
		except (urllib.error.URLError, ConnectionError, TimeoutError, OSError) as error:
			raise _NoAnswer(str(getattr(error, "reason", error))) from error

	def _json(self, path, body=None):
		data = None
		headers = {}
		if body is not None:
			data = json.dumps(body).encode("utf-8")
			headers = {"Content-Type": "application/json"}
		return json.loads(self._open(path, data, headers).decode("utf-8") or "null")

	def check_alive(self):
		"""Stops the run in one line when nothing answers at the address."""
		try:
			self._open("/system_stats", wait=5.0)
		except _NoAnswer:
			raise WorkbenchError(
				"Nothing answers at %s (\"server\" in %s). Start Comfy Desktop, or set the address its console shows."
				% (self.server, self.setting_name)) from None

	def models(self):
		"""The checkpoint files ComfyUI offers, or None when it does not say."""
		try:
			info = self._json("/object_info/CheckpointLoaderSimple")
		except _HttpRefused:
			return None
		except _NoAnswer as error:
			raise self._gone(error) from None
		try:
			spec = info["CheckpointLoaderSimple"]["input"]["required"]["ckpt_name"]
		except (KeyError, TypeError):
			return None
		# Older ComfyUI lists the names directly; newer gives ["COMBO", {"options": [...]}].
		if isinstance(spec, list) and spec and isinstance(spec[0], list):
			return [str(name) for name in spec[0]]
		if isinstance(spec, list) and len(spec) > 1 and isinstance(spec[1], dict) and "options" in spec[1]:
			return [str(name) for name in spec[1]["options"]]
		return None

	def upload(self, name, png_bytes):
		"""Puts a PNG in ComfyUI's input folder; returns the name LoadImage takes."""
		boundary = "meltdown" + uuid.uuid4().hex
		parts = []
		for field, value in (("overwrite", "true"), ("type", "input")):
			parts.append(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % (boundary, field, value)).encode())
		parts.append(("--%s\r\nContent-Disposition: form-data; name=\"image\"; filename=\"%s\"\r\nContent-Type: image/png\r\n\r\n" % (boundary, name)).encode())
		parts.append(png_bytes)
		parts.append(("\r\n--%s--\r\n" % boundary).encode())
		try:
			answer = json.loads(self._open("/upload/image", b"".join(parts), {"Content-Type": "multipart/form-data; boundary=" + boundary}))
		except _NoAnswer as error:
			raise self._gone(error) from None
		except _HttpRefused as error:
			raise WorkbenchError("ComfyUI refused the image upload (%d): %s" % (error.code, error.text())) from None
		subfolder = answer.get("subfolder") or ""
		return "%s/%s" % (subfolder, answer["name"]) if subfolder else answer["name"]

	def run(self, graph, label):
		"""Queues `graph`, waits for it and returns the PNG bytes of its saved image."""
		try:
			queued = self._json("/prompt", {"prompt": graph, "client_id": self.client_id})
		except _NoAnswer as error:
			raise self._gone(error) from None
		except _HttpRefused as error:
			raise WorkbenchError("ComfyUI refused the %s job: %s" % (label, error.text())) from None
		prompt_id = queued["prompt_id"]
		deadline = time.monotonic() + self.timeout_s
		while True:
			try:
				history = self._json("/history/" + urllib.parse.quote(prompt_id))
			except _NoAnswer as error:
				raise self._gone(error) from None
			except _HttpRefused as error:
				raise WorkbenchError("ComfyUI did not report on the %s job (%d)" % (label, error.code)) from None
			entry = (history or {}).get(prompt_id)
			if entry:
				status = entry.get("status") or {}
				if status.get("status_str") == "error":
					raise WorkbenchError("The %s job failed in ComfyUI: %s" % (label, _error_text(status)))
				if status.get("completed", True) and entry.get("outputs"):
					return self._fetch(entry["outputs"], label)
			if time.monotonic() > deadline:
				raise WorkbenchError("The %s job did not finish within %d s (\"job_timeout_s\" in %s)"
					% (label, self.timeout_s, self.setting_name))
			time.sleep(self.poll_s)

	def _fetch(self, outputs, label):
		for output in outputs.values():
			for image in output.get("images", []):
				query = urllib.parse.urlencode({"filename": image["filename"],
					"subfolder": image.get("subfolder", ""), "type": image.get("type", "output")})
				try:
					return self._open("/view?" + query)
				except _NoAnswer as error:
					raise self._gone(error) from None
				except _HttpRefused as error:
					raise WorkbenchError("ComfyUI would not hand over the %s image (%d)" % (label, error.code)) from None
		raise WorkbenchError("The %s job finished without an image" % label)

	def _gone(self, error):
		return WorkbenchError("ComfyUI at %s stopped answering (%s). Is Comfy Desktop still running?" % (self.server, error))


class _NoAnswer(Exception):
	pass


class _HttpRefused(Exception):
	def __init__(self, code, body):
		super().__init__(code)
		self.code = code
		self.body = body

	def text(self):
		"""The reason ComfyUI gives, from its JSON error when there is one."""
		try:
			data = json.loads(self.body.decode("utf-8"))
		except (ValueError, UnicodeDecodeError):
			return self.body.decode("utf-8", "replace").strip()[:300] or "no reason given"
		reasons = []
		error = data.get("error") if isinstance(data, dict) else None
		if isinstance(error, dict) and error.get("message"):
			reasons.append(str(error["message"]))
		for node in (data.get("node_errors") or {}).values() if isinstance(data, dict) else []:
			for item in node.get("errors", []):
				reasons.append("%s (%s)" % (item.get("message", ""), item.get("details", "")))
		return "; ".join(reasons) or "no reason given"


def _error_text(status):
	for kind, data in status.get("messages") or []:
		if kind == "execution_error" and isinstance(data, dict):
			return "%s in %s" % (data.get("exception_message", "").strip() or "an error", data.get("node_type", "a node"))
	return "no reason given"
