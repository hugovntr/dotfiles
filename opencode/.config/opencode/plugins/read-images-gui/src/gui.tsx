/** @jsxImportSource solid-js */
import {
  createEffect,
  createMemo,
  createSignal,
  For,
  Show,
  onCleanup,
} from "solid-js";
import {
  Command,
  ComposerPill,
  createKeyed,
  MenuItem,
  Panel,
  Plugin,
  type MountedSession,
  type PanelTab,
} from "@opencode/plugin/gui";
import { Browser } from "@opencode/plugin/gui/browser";
import { ReadImageRpc } from "./rpc.js";

const MIME_BY_EXT: Record<string, string> = {
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".gif": "image/gif",
  ".webp": "image/webp",
};

function getMime(p: unknown): string | null {
  if (typeof p !== "string" || !p) return null;
  const dot = p.lastIndexOf(".");
  if (dot === -1) return null;
  return MIME_BY_EXT[p.slice(dot).toLowerCase()] ?? null;
}

function resolvePath(directory: string, rawPath: string): string {
  if (rawPath.startsWith("/")) return rawPath;
  const base = directory.endsWith("/") ? directory.slice(0, -1) : directory;
  const rel = rawPath.startsWith("./") ? rawPath.slice(2) : rawPath;
  return `${base}/${rel}`;
}

interface ReadImageItem {
  path: string;
  dataUrl?: string;
}

function isValidDataImageUri(val: unknown): val is string {
  if (typeof val !== "string" || !val.startsWith("data:image/")) return false;
  const commaIdx = val.indexOf(",");
  // Reject truncated URIs like "data:image/jpeg;base64," that have no payload after the comma
  return commaIdx !== -1 && val.length - commaIdx > 64;
}

function extractDataUrlFromPart(part: any): string | undefined {
  const contentList = part?.state?.content ?? part?.content;
  if (!Array.isArray(contentList)) return undefined;

  for (const item of contentList) {
    if (!item || typeof item !== "object") continue;
    const candidate = item.uri ?? item.url ?? item.dataUrl ?? item.src;
    if (isValidDataImageUri(candidate)) return candidate;
  }

  return undefined;
}

function getReadImages(session: MountedSession): ReadImageItem[] {
  const data = session.server.data as any;
  const messages = data?.session?.message?.list?.(session.id) ?? [];
  const byPath = new Map<string, ReadImageItem>();

  for (const msg of messages) {
    const items = msg?.content ?? msg?.parts ?? [];
    for (const part of items) {
      if (
        part?.type === "tool" &&
        (part?.name === "read" || part?.tool === "read")
      ) {
        const input = part?.state?.input ?? part?.input ?? part?.args ?? {};
        const raw = input.filePath ?? input.file_path ?? input.path;
        const mime = getMime(raw);
        if (mime && typeof raw === "string") {
          const fullPath = resolvePath(session.directory, raw);
          const existing = byPath.get(fullPath);
          const dataUrl = extractDataUrlFromPart(part) ?? existing?.dataUrl;
          byPath.set(fullPath, { path: fullPath, dataUrl });
        }
      }
    }
  }

  return [...byPath.values()].reverse();
}

function ImageLightbox(props: {
  readonly Dialog: any;
  readonly items: ReadImageItem[];
  readonly initialIndex: number;
  readonly fetchImage: (path: string) => Promise<string | undefined>;
  readonly onOpenFile: (path: string) => void;
  readonly onClose: () => void;
}) {
  const DialogComponent = props.Dialog;
  const [index, setIndex] = createSignal(props.initialIndex);
  const [src, setSrc] = createSignal<string | undefined>(undefined);

  const current = () => props.items[index()] ?? props.items[0];
  const total = () => props.items.length;

  const prev = () => setIndex((i) => (i - 1 + total()) % total());
  const next = () => setIndex((i) => (i + 1) % total());

  createEffect(() => {
    const item = current();
    if (!item) return;
    if (item.dataUrl) {
      setSrc(item.dataUrl);
      return;
    }
    setSrc(undefined);
    props.fetchImage(item.path).then((url) => {
      if (current()?.path === item.path) setSrc(url);
    });
  });

  createEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "ArrowLeft") {
        e.preventDefault();
        prev();
      } else if (e.key === "ArrowRight") {
        e.preventDefault();
        next();
      } else if (e.key === "Escape") {
        e.preventDefault();
        props.onClose();
      }
    };
    window.addEventListener("keydown", onKeyDown);
    onCleanup(() => window.removeEventListener("keydown", onKeyDown));
  });

  const fileName = () =>
    current()?.path.split("/").pop() ?? current()?.path ?? "";

  return (
    <DialogComponent title={`${fileName()} (${index() + 1} / ${total()})`} fit>
      <div
        style={{
          display: "flex",
          "flex-direction": "column",
          gap: "12px",
          padding: "8px 16px 16px",
          "max-width": "88vw",
          "max-height": "84vh",
        }}
      >
        <div
          style={{
            display: "flex",
            "align-items": "center",
            "justify-content": "center",
            background: "rgba(0, 0, 0, 0.35)",
            "border-radius": "8px",
            overflow: "hidden",
            "min-width": "320px",
            "min-height": "240px",
            "max-height": "68vh",
          }}
        >
          <Show
            when={src()}
            fallback={
              <div style={{ padding: "24px", opacity: 0.7 }}>
                Loading full resolution...
              </div>
            }
          >
            <img
              src={src()}
              alt={fileName()}
              style={{
                "max-width": "84vw",
                "max-height": "68vh",
                "object-fit": "contain",
                display: "block",
              }}
            />
          </Show>
        </div>

        <div
          style={{
            display: "flex",
            "align-items": "center",
            "justify-content": "space-between",
            gap: "12px",
            "font-size": "12px",
          }}
        >
          <span style={{ opacity: 0.75, "word-break": "break-all" }}>
            {current()?.path}
          </span>

          <div
            style={{
              display: "flex",
              "align-items": "center",
              gap: "8px",
              "flex-shrink": "0",
            }}
          >
            <Show when={total() > 1}>
              <button
                type="button"
                onClick={prev}
                style={{
                  padding: "4px 10px",
                  "border-radius": "6px",
                  border:
                    "1px solid var(--border-base, rgba(128,128,128,0.35))",
                  background: "transparent",
                  color: "inherit",
                  cursor: "pointer",
                }}
              >
                ← Prev
              </button>
              <button
                type="button"
                onClick={next}
                style={{
                  padding: "4px 10px",
                  "border-radius": "6px",
                  border:
                    "1px solid var(--border-base, rgba(128,128,128,0.35))",
                  background: "transparent",
                  color: "inherit",
                  cursor: "pointer",
                }}
              >
                Next →
              </button>
            </Show>
            <button
              type="button"
              onClick={() => {
                const p = current()?.path;
                if (p) {
                  props.onClose();
                  props.onOpenFile(p);
                }
              }}
              style={{
                padding: "4px 10px",
                "border-radius": "6px",
                border: "1px solid var(--border-base, rgba(128,128,128,0.35))",
                background: "transparent",
                color: "inherit",
                cursor: "pointer",
              }}
            >
              Open Tab
            </button>
          </div>
        </div>
      </div>
    </DialogComponent>
  );
}

function ImageCard(props: {
  readonly item: ReadImageItem;
  readonly fetchImage: (path: string) => Promise<string | undefined>;
  readonly onInspect: () => void;
}) {
  const [fetchedUrl, setFetchedUrl] = createSignal<string | undefined>(
    undefined,
  );
  const [failed, setFailed] = createSignal(false);

  createEffect(() => {
    if (props.item.dataUrl || fetchedUrl() || failed()) return;
    props
      .fetchImage(props.item.path)
      .then((url) => {
        if (url) setFetchedUrl(url);
        else setFailed(true);
      })
      .catch(() => setFailed(true));
  });

  const src = () => props.item.dataUrl ?? fetchedUrl();
  const fileName = () => props.item.path.split("/").pop() ?? props.item.path;

  return (
    <div
      style={{
        "flex-shrink": "0",
        border: "1px solid var(--border-base, rgba(128,128,128,0.25))",
        "border-radius": "8px",
        overflow: "hidden",
        cursor: "zoom-in",
      }}
      onClick={props.onInspect}
      title={`Click to inspect ${props.item.path}`}
    >
      <Show
        when={src()}
        fallback={
          <div style={{ padding: "12px", "font-size": "12px", opacity: 0.6 }}>
            {failed()
              ? `File unavailable on disk (${fileName()})`
              : `Loading ${fileName()}...`}
          </div>
        }
      >
        <img
          src={src()}
          alt={fileName()}
          style={{
            width: "100%",
            height: "auto",
            display: "block",
            "max-height": "420px",
            "object-fit": "contain",
            background: "rgba(0,0,0,0.15)",
          }}
        />
      </Show>
      <div
        style={{
          padding: "6px 10px",
          "font-size": "12px",
          opacity: 0.85,
          "word-break": "break-all",
        }}
      >
        {fileName()}
      </div>
    </div>
  );
}

function ReadImagesView(props: {
  readonly session: MountedSession;
  readonly fetchImage: (path: string) => Promise<string | undefined>;
  readonly onOpenFile: (path: string) => void;
  readonly onInspect: (items: ReadImageItem[], index: number) => void;
}) {
  const images = createMemo(() => getReadImages(props.session));

  return (
    <div
      style={{
        padding: "12px",
        display: "flex",
        "flex-direction": "column",
        gap: "12px",
        "overflow-y": "auto",
        "min-height": "0",
        height: "100%",
        "box-sizing": "border-box",
      }}
    >
      <Show
        when={images().length > 0}
        fallback={
          <div style={{ opacity: 0.6, "font-size": "13px" }}>
            No images read in this session yet.
          </div>
        }
      >
        <For each={images()}>
          {(item, index) => (
            <ImageCard
              item={item}
              fetchImage={props.fetchImage}
              onInspect={() => props.onInspect(images(), index())}
            />
          )}
        </For>
      </Show>
    </div>
  );
}

export default Plugin.define({
  i18n: {
    en: {
      "panel.title": "Read Images",
      "command.toggle": "Toggle Read Images Panel",
    },
  },
  setup(ctx) {
    const browser = ctx.use(Browser);
    const openedPanels = new Set<string>();
    const rpcCache = new Map<string, Promise<string | undefined>>();

    const fetchImage = (filePath: string): Promise<string | undefined> => {
      const existing = rpcCache.get(filePath);
      if (existing) return existing;

      const req = ctx.client
        .rpc(ReadImageRpc)
        .readImage({ path: filePath })
        .then((res) => res?.dataUrl)
        .catch((err) => {
          console.warn(
            "[read-images-gui] RPC readImage failed:",
            filePath,
            err,
          );
          return undefined;
        });

      rpcCache.set(filePath, req);
      return req;
    };

    const openInBrowser = (session: MountedSession, filePath: string) => {
      const live = browser();
      if (live.status === "active" && live.value.canOpen(session, filePath)) {
        live.value.openFile(session, filePath);
      }
    };

    const openLightbox = (
      session: MountedSession,
      items: ReadImageItem[],
      index: number,
    ) => {
      ctx.dialogs.open((close) => (
        <ImageLightbox
          Dialog={ctx.ui.Dialog}
          items={items}
          initialIndex={index}
          fetchImage={fetchImage}
          onOpenFile={(filePath) => openInBrowser(session, filePath)}
          onClose={close}
        />
      ));
    };

    const imagesTab: PanelTab = {
      id: "images",
      get title() {
        return ctx.t("panel.title");
      },
      closable: "compact",
      fallback: true,
    };

    ctx.add(Panel, {
      id: "images",
      region: "side",
      list: (input) => (input.open.includes("images") ? [imagesTab] : []),
      render: (props) => (
        <ReadImagesView
          session={props.session}
          fetchImage={fetchImage}
          onInspect={(items, idx) => openLightbox(props.session, items, idx)}
        />
      ),
    });

    ctx.add(
      Command,
      (): Command => ({
        id: "toggle",
        title: ctx.t("command.toggle"),
        bind: "mod+shift+i",
        enabled: !!ctx.sessions.current(),
        run: () => {
          const session = ctx.sessions.current();
          if (session) ctx.layout.toggle(`${ctx.id}:images`, session);
        },
      }),
    );

    ctx.add(MenuItem, (): MenuItem => {
      const session = ctx.sessions.current();
      return {
        menu: "session.panel",
        id: "open",
        title: ctx.t("panel.title"),
        icon: "image",
        keybind: `${ctx.id}.toggle`,
        opened:
          !!session &&
          ctx.layout.state(`${ctx.id}:images`, session) !== "closed",
        run: () => {
          if (session) ctx.layout.open(`${ctx.id}:images`, session);
        },
      };
    });

    ctx.add(ComposerPill, {
      id: "read-images-pill",
      show: (input) => {
        const imgs = getReadImages(input.session);
        if (imgs.length === 0) return undefined;
        return {
          icon: "image",
          label: `${imgs.length} image${imgs.length === 1 ? "" : "s"} read`,
          run: () =>
            ctx.layout.open(`${ctx.id}:images`, input.session, {
              tab: "select",
            }),
        };
      },
    });

    createKeyed(
      () => {
        const session = ctx.sessions.current();
        if (!session) return undefined;
        const imgs = getReadImages(session);
        return imgs.length > 0 ? `${session.key}:${imgs.length}` : undefined;
      },
      () => {
        const session = ctx.sessions.current();
        if (!session) return;
        const key = `${session.key}:${getReadImages(session).length}`;
        if (!openedPanels.has(key)) {
          openedPanels.add(key);
          ctx.layout.open(`${ctx.id}:images`, session, {
            tab: "select",
            background: true,
          });
        }
      },
    );
  },
});
