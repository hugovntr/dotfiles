/** @jsxImportSource @opentui/solid */
import { createEffect, createMemo, createSignal, For, Show } from "solid-js";
import { Plugin, usePlugin } from "@opencode/plugin/tui";
import { ReadImageRpc } from "./rpc.js";

const IMAGE_EXTS = new Set([".png", ".jpg", ".jpeg", ".gif", ".webp"]);

function isImagePath(p: unknown): p is string {
  if (typeof p !== "string" || !p) return false;
  const dot = p.lastIndexOf(".");
  if (dot === -1) return false;
  return IMAGE_EXTS.has(p.slice(dot).toLowerCase());
}

function resolvePath(directory: string, rawPath: string): string {
  if (rawPath.startsWith("/")) return rawPath;
  const base = directory.endsWith("/") ? directory.slice(0, -1) : directory;
  const rel = rawPath.startsWith("./") ? rawPath.slice(2) : rawPath;
  return `${base}/${rel}`;
}

export default Plugin.define({
  id: "local.read-images-tui",
  setup(context) {
    const getDirectory = () =>
      (context.location ?? context.data.location.default())?.directory ??
      process.cwd();

    const getCurrentSessionID = (): string | undefined => {
      const route = context.ui.router.current() as
        | { type?: string; sessionID?: string }
        | undefined;
      return route?.type === "session" ? route.sessionID : undefined;
    };

    const getReadImages = (sessionID: string): string[] => {
      const messages = context.data.session.message.list(sessionID) ?? [];
      const directory = getDirectory();
      const byPath = new Set<string>();

      for (const msg of messages) {
        const items = (msg as any)?.content ?? (msg as any)?.parts ?? [];
        for (const part of items) {
          if (
            part?.type === "tool" &&
            (part?.name === "read" || part?.tool === "read")
          ) {
            const input = part?.state?.input ?? part?.input ?? part?.args ?? {};
            const raw = input.filePath ?? input.file_path ?? input.path;
            if (isImagePath(raw)) {
              const fullPath = resolvePath(directory, raw);
              byPath.delete(fullPath);
              byPath.add(fullPath);
            }
          }
        }
      }

      return [...byPath].reverse();
    };

    const openImage = async (
      filePath: string,
      mode: "quicklook" | "preview" = "quicklook",
    ) => {
      try {
        await context.client
          .rpc(ReadImageRpc)
          .openImage({ path: filePath, mode });
      } catch (err: any) {
        context.ui.toast.show({
          title: "Read Images",
          message: err?.message ?? `Failed to open ${filePath}`,
          variant: "error",
        });
      }
    };

    const showImagePicker = async () => {
      const sessionID = getCurrentSessionID();
      if (!sessionID) {
        context.ui.toast.show({
          title: "Read Images",
          message: "Open a session first to inspect read images.",
          variant: "warning",
        });
        return;
      }

      await context.data.session.message.sync(sessionID);
      const images = getReadImages(sessionID);

      if (images.length === 0) {
        context.ui.toast.show({
          title: "Read Images",
          message: "No images have been read in this session yet.",
          variant: "info",
        });
        return;
      }

      const selected = await context.ui.dialog.select({
        title: `Read Images (${images.length} — newest first)`,
        options: images.map((filePath, idx) => ({
          title: `${idx + 1}. ${filePath.split("/").pop() ?? filePath}`,
          value: filePath,
          description: context.ui.format.path(filePath),
        })),
        actions: [
          {
            bind: "ctrl+o",
            title: "Open in Preview",
            onTrigger: (value) => {
              if (typeof value === "string") void openImage(value, "preview");
            },
          },
          {
            bind: "ctrl+l",
            title: "Toggle Side Panel",
            selection: "none",
            onTrigger: () => {
              context.ui.dialog.clear();
              context.ui.panel.open("read-images.panel");
            },
          },
        ],
      });

      if (typeof selected === "string") {
        await openImage(selected, "quicklook");
      }
    };

    // 1. Global commands: Ctrl+Alt+O (or /images) for picker, Ctrl+Alt+I for side panel
    context.keymap.layer(() => ({
      mode: "global",
      commands: [
        {
          id: "read-images.open",
          title: "Show Read Images",
          group: "Session",
          bind: "ctrl+alt+o",
          palette: true,
          slash: { name: "images", aliases: ["img"] },
          run: () => void showImagePicker(),
        },
        {
          id: "read-images.panel",
          title: "Toggle Read Images Side Panel",
          group: "Session",
          bind: "ctrl+alt+i",
          palette: true,
          run: () => {
            if (context.ui.panel.current() === "read-images.panel") {
              context.ui.panel.close();
            } else {
              context.ui.panel.open("read-images.panel");
            }
          },
        },
      ],
    }));

    // 2. Interactive side panel with cursor selection, Quick Look launch, and Esc/q exit
    function SideImagePanel(props: { readonly panel: any }) {
      const ctx = usePlugin();
      const [cursor, setCursor] = createSignal(0);
      const images = createMemo(() => getReadImages(props.panel.sessionID));

      createEffect(() => {
        const len = images().length;
        if (len > 0 && cursor() >= len) setCursor(len - 1);
      });

      // Active whenever this panel is open/focused so you can navigate and exit cleanly
      ctx.keymap.layer(() => ({
        mode: "global",
        priority: 20,
        commands: [
          {
            id: "read-images.panel.down",
            title: "Next Image",
            bind: "down",
            enabled: () => props.panel.focused && images().length > 0,
            run: () => setCursor((c) => (c + 1) % images().length),
          },
          {
            id: "read-images.panel.up",
            title: "Previous Image",
            bind: "up",
            enabled: () => props.panel.focused && images().length > 0,
            run: () =>
              setCursor((c) => (c - 1 + images().length) % images().length),
          },
          {
            id: "read-images.panel.inspect",
            title: "Quick Look Image",
            bind: "return",
            enabled: () => props.panel.focused && images().length > 0,
            run: () => {
              const target = images()[cursor()];
              if (target) void openImage(target, "quicklook");
            },
          },
          {
            id: "read-images.panel.preview",
            title: "Open in Preview",
            bind: "o",
            enabled: () => props.panel.focused && images().length > 0,
            run: () => {
              const target = images()[cursor()];
              if (target) void openImage(target, "preview");
            },
          },
          {
            id: "read-images.panel.close",
            title: "Close Read Images Panel",
            bind: "escape",
            enabled: () => props.panel.focused,
            run: () => ctx.ui.panel.close(),
          },
        ],
      }));

      return (
        <box flexDirection="column" padding={1} gap={1}>
          <text fg={ctx.theme.text.base}>
            Read Images ({images().length}) — newest first
          </text>
          <text fg={ctx.theme.text.muted}>
            ↑/↓ move · Enter Quick Look · o Preview · Esc close
          </text>
          <Show
            when={images().length > 0}
            fallback={
              <text fg={ctx.theme.text.muted}>No images read yet.</text>
            }
          >
            <For each={images()}>
              {(filePath, idx) => {
                const selected = () => idx() === cursor();
                return (
                  <box flexDirection="column">
                    <text
                      fg={
                        selected() ? ctx.theme.text.accent : ctx.theme.text.base
                      }
                    >
                      {selected() ? "▸ " : "  "}
                      {idx() + 1}. {filePath.split("/").pop() ?? filePath}
                    </text>
                    <text fg={ctx.theme.text.muted}>
                      {"   "}
                      {ctx.ui.format.path(filePath)}
                    </text>
                  </box>
                );
              }}
            </For>
          </Show>
        </box>
      );
    }

    const stopPanel = context.ui.slot({
      append: "session.panel",
      render: (panel) => (
        <Show when={panel.name === "read-images.panel"}>
          <SideImagePanel panel={panel} />
        </Show>
      ),
    });

    return () => stopPanel();
  },
});
