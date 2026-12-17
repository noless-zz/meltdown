#!/usr/bin/env python3
"""A stand-in for ComfyUI's local HTTP API, for tools/test_skin_workbench.sh (#1866).

It answers the calls tools/comfy_client.py makes, with no GPU and no model: a
text-to-image job returns a picture that does not repeat (two colour ramps), a
repaint job returns flat grey at the uploaded image's size. Every queued graph is
appended to the log as one JSON line, so the test can check what was sent.

Usage: standin.py <port file> <log file> [--models a,b] [--fail-at N] [--die-at N]
  --fail-at N  the Nth queued job ends in an execution error
  --die-at N   the server exits while the Nth queued job runs
"""

import argparse
import json
import os
import sys
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
import skin_png  # noqa: E402

STATE = {"queued": 0, "jobs": {}, "uploads": {}, "outputs": {}}
TEMP = os.environ.get("TMPDIR", "/tmp")


def picture(size):
	"""Ramps in x and y: the left edge does not meet the right, nor the top the bottom.

	Green and blue ramp over a dim red, so no pixel reads as the hazards' reserved
	pink (tools/skin_warning.py, #2452) and the pickup, robot and hazard slots pass."""
	out = bytearray(size * size * 4)
	for y in range(size):
		for x in range(size):
			out[(y * size + x) * 4:(y * size + x) * 4 + 4] = bytes((40, 20 + x * 200 // size, 20 + y * 200 // size, 255))
	return out


def png(size, rgba):
	path = os.path.join(TEMP, "standin_%s.png" % uuid.uuid4().hex)
	skin_png.write(path, size, size, rgba, False)
	with open(path, "rb") as handle:
		data = handle.read()
	os.remove(path)
	return data


class Handler(BaseHTTPRequestHandler):
	def log_message(self, *args):
		pass

	def _send(self, code, body, kind="application/json"):
		data = body if isinstance(body, bytes) else json.dumps(body).encode()
		self.send_response(code)
		self.send_header("Content-Type", kind)
		self.send_header("Content-Length", str(len(data)))
		self.end_headers()
		self.wfile.write(data)

	def do_GET(self):
		url = urlparse(self.path)
		if url.path == "/system_stats":
			return self._send(200, {"system": {"comfyui_version": "stand-in"}})
		if url.path == "/object_info/CheckpointLoaderSimple":
			spec = ["COMBO", {"options": ARGS.models.split(",")}]
			return self._send(200, {"CheckpointLoaderSimple": {"input": {"required": {"ckpt_name": spec}}}})
		if url.path.startswith("/history/"):
			job_id = url.path[len("/history/"):]
			job = STATE["jobs"].get(job_id)
			if job is None:
				return self._send(200, {})
			job["polls"] += 1
			if job["number"] == ARGS.die_at:
				os._exit(0)
			if job["polls"] < 2:
				return self._send(200, {})
			if job["number"] == ARGS.fail_at:
				status = {"status_str": "error", "completed": False, "messages": [
					["execution_error", {"node_type": "KSampler", "exception_message": "stand-in: out of video memory"}]]}
				return self._send(200, {job_id: {"status": status, "outputs": {}}})
			name = "out_%d.png" % job["number"]
			STATE["outputs"][name] = job["image"]
			outputs = {job["save"]: {"images": [{"filename": name, "subfolder": "meltdown", "type": "output"}]}}
			return self._send(200, {job_id: {"status": {"status_str": "success", "completed": True, "messages": []}, "outputs": outputs}})
		if url.path == "/view":
			query = parse_qs(url.query)
			data = STATE["outputs"].get(query.get("filename", [""])[0])
			return self._send(200, data, "image/png") if data else self._send(404, {"error": "no such file"})
		return self._send(404, {"error": "unknown path"})

	def do_POST(self):
		length = int(self.headers.get("Content-Length", "0"))
		body = self.rfile.read(length)
		url = urlparse(self.path)
		if url.path == "/upload/image":
			boundary = self.headers["Content-Type"].split("boundary=", 1)[1].encode()
			for part in body.split(b"--" + boundary):
				head, _, data = part.partition(b"\r\n\r\n")
				if b'name="image"' in head:
					name = head.split(b'filename="', 1)[1].split(b'"', 1)[0].decode()
					STATE["uploads"][name] = data[:-2] if data.endswith(b"\r\n") else data
					return self._send(200, {"name": name, "subfolder": "", "type": "input"})
			return self._send(400, {"error": "no image"})
		if url.path == "/prompt":
			graph = json.loads(body)["prompt"]
			with open(ARGS.log, "a", encoding="utf-8") as handle:
				handle.write(json.dumps(graph) + "\n")
			loader = next(node for node in graph.values() if node["class_type"] == "CheckpointLoaderSimple")
			if loader["inputs"]["ckpt_name"] not in ARGS.models.split(","):
				return self._send(400, {"error": {"type": "prompt_outputs_failed_validation", "message": "Prompt outputs failed validation"},
					"node_errors": {"1": {"errors": [{"message": "Value not in list", "details": "ckpt_name"}]}}})
			STATE["queued"] += 1
			save = next(key for key, node in graph.items() if node["class_type"] == "SaveImage")
			empty = [node for node in graph.values() if node["class_type"] == "EmptyLatentImage"]
			if empty:
				size = int(empty[0]["inputs"]["width"])
				image = png(size, picture(size))
			else:
				name = next(node for node in graph.values() if node["class_type"] == "LoadImage")["inputs"]["image"]
				path = os.path.join(TEMP, "standin_in_%s.png" % uuid.uuid4().hex)
				with open(path, "wb") as handle:
					handle.write(STATE["uploads"][name])
				size = skin_png.read(path)[0]
				os.remove(path)
				image = png(size, bytearray([90, 90, 90, 255] * size * size))
			job_id = uuid.uuid4().hex
			STATE["jobs"][job_id] = {"number": STATE["queued"], "polls": 0, "image": image, "save": save}
			return self._send(200, {"prompt_id": job_id, "number": STATE["queued"]})
		return self._send(404, {"error": "unknown path"})


if __name__ == "__main__":
	parser = argparse.ArgumentParser()
	parser.add_argument("port_file")
	parser.add_argument("log")
	parser.add_argument("--models", default="sd_xl_base_1.0.safetensors")
	parser.add_argument("--fail-at", type=int, default=0)
	parser.add_argument("--die-at", type=int, default=0)
	ARGS = parser.parse_args()
	server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
	with open(ARGS.port_file + ".tmp", "w") as handle:
		handle.write(str(server.server_address[1]))
	os.replace(ARGS.port_file + ".tmp", ARGS.port_file)
	server.serve_forever()
