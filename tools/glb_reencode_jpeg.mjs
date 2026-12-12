// Re-encodes every embedded JPEG of the given GLB files with ImageMagick and
// rewrites the files in place. Godot 4.7.2's libjpeg-turbo rejects some JPEGs
// that Blender 5.3 writes (ERR_PARSE_ERROR "Couldn't load image index"),
// while the same pixels re-encoded by `magick` load fine (2026-12-12, F-17).
//
// Usage (repository root): node tools/glb_reencode_jpeg.mjs <file.glb>...
// Needs `magick` on PATH. Non-image buffer views keep their bytes; every view
// is re-packed at a 4-byte boundary.
import { readFileSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";

const JSON_CHUNK = 0x4e4f534a;
const BIN_CHUNK = 0x004e4942;
const pad4 = (n) => (n + 3) & ~3;

function reencode(path) {
	const glb = readFileSync(path);
	if (glb.readUInt32LE(0) !== 0x46546c67) throw new Error(`${path}: not a GLB`);
	const jsonLength = glb.readUInt32LE(12);
	if (glb.readUInt32LE(16) !== JSON_CHUNK) throw new Error(`${path}: first chunk is not JSON`);
	const gltf = JSON.parse(glb.subarray(20, 20 + jsonLength).toString("utf8"));
	const binHeader = 20 + jsonLength;
	if (glb.readUInt32LE(binHeader + 4) !== BIN_CHUNK) throw new Error(`${path}: second chunk is not BIN`);
	const bin = glb.subarray(binHeader + 8, binHeader + 8 + glb.readUInt32LE(binHeader));
	const jpegViews = new Set((gltf.images ?? []).filter((i) => i.mimeType === "image/jpeg").map((i) => i.bufferView));
	const parts = [];
	let offset = 0;
	gltf.bufferViews.forEach((view, index) => {
		if (view.buffer !== 0) throw new Error(`${path}: view ${index} is not in the GLB buffer`);
		let bytes = bin.subarray(view.byteOffset ?? 0, (view.byteOffset ?? 0) + view.byteLength);
		if (jpegViews.has(index)) {
			bytes = execFileSync("magick", ["jpg:-", "-strip", "-quality", "90", "jpg:-"], { input: bytes, maxBuffer: 1 << 28 });
		}
		view.byteOffset = offset;
		view.byteLength = bytes.length;
		parts.push(bytes, Buffer.alloc(pad4(bytes.length) - bytes.length));
		offset = pad4(offset + bytes.length);
	});
	gltf.buffers[0].byteLength = offset;
	const newBin = Buffer.concat(parts);
	let json = Buffer.from(JSON.stringify(gltf), "utf8");
	json = Buffer.concat([json, Buffer.alloc(pad4(json.length) - json.length, 0x20)]);
	const header = Buffer.alloc(12);
	header.writeUInt32LE(0x46546c67, 0);
	header.writeUInt32LE(2, 4);
	header.writeUInt32LE(12 + 8 + json.length + 8 + newBin.length, 8);
	const chunk = (type, data) => {
		const head = Buffer.alloc(8);
		head.writeUInt32LE(data.length, 0);
		head.writeUInt32LE(type, 4);
		return Buffer.concat([head, data]);
	};
	writeFileSync(path, Buffer.concat([header, chunk(JSON_CHUNK, json), chunk(BIN_CHUNK, newBin)]));
	return jpegViews.size;
}

const files = process.argv.slice(2);
if (files.length === 0) {
	console.error("usage: node tools/glb_reencode_jpeg.mjs <file.glb>...");
	process.exit(2);
}
for (const file of files) console.log(`${file}: ${reencode(file)} JPEG(s) re-encoded`);
