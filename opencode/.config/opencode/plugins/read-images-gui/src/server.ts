import { spawn } from "node:child_process";
import fs from "node:fs/promises";
import path from "node:path";
import { Plugin } from "@opencode/plugin";
import { ReadImageRpc } from "./rpc.js";

const MIME_BY_EXT: Record<string, string> = {
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".gif": "image/gif",
  ".webp": "image/webp",
};

export default Plugin.define({
  id: "local.read-images-server",
  async setup(ctx) {
    await ctx.rpc.register(ReadImageRpc, {
      readImage: async (input, context) => {
        const { path: filePath } = input as { path: string };
        const ext = path.extname(filePath).toLowerCase();
        const mime = MIME_BY_EXT[ext];
        if (!mime) {
          return context.error("read_failed", "Unsupported image type", {
            message: ext,
          });
        }
        try {
          const buf = await fs.readFile(filePath);
          return { dataUrl: `data:${mime};base64,${buf.toString("base64")}` };
        } catch (err: any) {
          return context.error("read_failed", "Could not read file", {
            message: err?.message ?? String(err),
          });
        }
      },
      openImage: async (input, context) => {
        const { path: filePath, mode } = input as {
          path: string;
          mode?: string;
        };
        try {
          if (mode === "preview") {
            const child = spawn("open", ["-a", "Preview", filePath], {
              detached: true,
              stdio: "ignore",
            });
            child.unref();
            return { ok: true };
          }

          const child = spawn("qlmanage", ["-p", filePath], {
            detached: true,
            stdio: "ignore",
          });
          child.unref();

          // Bring the unbundled qlmanage window in front of Ghostty
          if (child.pid) {
            setTimeout(() => {
              const activate = spawn(
                "osascript",
                [
                  "-e",
                  `tell application "System Events" to set frontmost of every process whose unix id is ${child.pid} to true`,
                ],
                { detached: true, stdio: "ignore" },
              );
              activate.unref();
            }, 150);
          }

          return { ok: true };
        } catch (err: any) {
          return context.error("open_failed", "Could not open image", {
            message: err?.message ?? String(err),
          });
        }
      },
    });
  },
});
