import { Rpc } from "@opencode/plugin/rpc";

export const ReadImageRpc = Rpc.define({
  id: "read-images-gui",
  methods: {
    readImage: {
      input: {
        type: "object",
        properties: { path: { type: "string" } },
        required: ["path"],
        additionalProperties: false,
      },
      output: {
        type: "object",
        properties: { dataUrl: { type: "string" } },
        required: ["dataUrl"],
        additionalProperties: false,
      },
      errors: {
        read_failed: {
          type: "object",
          properties: { message: { type: "string" } },
          required: ["message"],
          additionalProperties: false,
        },
      },
    },
    openImage: {
      input: {
        type: "object",
        properties: {
          path: { type: "string" },
          mode: { type: "string" },
        },
        required: ["path"],
        additionalProperties: false,
      },
      output: {
        type: "object",
        properties: { ok: { type: "boolean" } },
        required: ["ok"],
        additionalProperties: false,
      },
      errors: {
        open_failed: {
          type: "object",
          properties: { message: { type: "string" } },
          required: ["message"],
          additionalProperties: false,
        },
      },
    },
  },
  events: {},
});
