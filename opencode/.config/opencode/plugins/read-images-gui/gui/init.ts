/**
 * read-images-gui — OpenCode Desktop (Rune) GUI plugin half (contract 1.22).
 *
 * Port of the legacy Electron GUI plugin. The server half
 * (src/server.ts, RPC id "read-images-gui") and the TUI half are untouched.
 *
 * What it does:
 *  - "Read Images" side panel: every image read with the read tool in the
 *    routed session, newest first, as cards. Source priority: the data URL
 *    carried by the tool part, else the file read from disk (workspace
 *    confined), else the server's readImage RPC.
 *  - Lightbox dialog: full-size view, prev/next (buttons and arrow keys),
 *    the full path, and "Open Tab" (embedded browser pane, Quick Look as
 *    fallback).
 *  - Command (mod+shift+i), a session + menu item, a composer pill with the
 *    image count, and a background auto-open when a session's image count
 *    changes.
 *
 * Message access: the Rune plugin API has no message store, so this reads
 * GET /api/session/<id>/message (first page order=desc, then cursor pages)
 * through Server.RequestAsync. Only the extracted image list is cached per
 * session — never the message history, which would exceed the Psychoscript
 * VM's 64 MiB heap in a long or image-heavy session. Renders read the cache
 * synchronously; signals redraw when it lands.
 */

const plugin = require("@opencode/plugin");
const ui = require("@opencode/ui");

const RPC_ID = "read-images-gui";
const MAX_SCAN_PAGES = 40;
const SCAN_PAGE_LIMIT = 100;
// Each retained data URL is ~200 KB, so an unbounded image list in an
// image-heavy session would blow the VM's 64 MiB heap. Keep the most recent
// MAX_IMAGES (messages arrive newest-first).
const MAX_IMAGES = 50;
const SCAN_DEBOUNCE = 0.35;

type ReadImageItem = { path: string; dataUrl?: string };

type MessageEntry = {
  status: "loading" | "ready" | "error";
  items: ReadImageItem[];
  directory: string;
  error?: string;
  stamp: number;
};

// ---------------------------------------------------------------------------
// Pure helpers
// ---------------------------------------------------------------------------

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

function isValidDataImageUri(val: unknown): val is string {
  if (typeof val !== "string" || !val.startsWith("data:image/")) return false;
  const commaIdx = val.indexOf(",");
  // Reject truncated URIs like "data:image/jpeg;base64," with no payload.
  return commaIdx !== -1 && val.length - commaIdx > 64;
}

function contentListsOfPart(part: any): any[][] {
  const lists: any[][] = [];
  const state = part && part.state;
  if (state) {
    if (Array.isArray(state.content)) lists.push(state.content);
    if (Array.isArray(state.output)) lists.push(state.output);
  }
  if (Array.isArray(part && part.content)) lists.push(part.content);
  return lists;
}

function extractDataUrlFromPart(part: any): string | undefined {
  for (const list of contentListsOfPart(part)) {
    for (const item of list) {
      if (!item || typeof item !== "object") continue;
      const candidate = item.uri ?? item.url ?? item.dataUrl ?? item.src;
      if (isValidDataImageUri(candidate)) return candidate;
    }
  }
  return undefined;
}

/**
 * Scan one page of messages (newest-first) and merge the images read with the
 * read tool into `byPath`, deduped by resolved path with the newest occurrence's
 * data URL winning — the legacy plugin's reversed list, preserved.
 *
 * Pages are extracted and then discarded one at a time: the full message
 * history is never retained. That keeps the plugin's Psychoscript VM well under
 * its 64 MiB heap limit, which a cached message list would blow in a long or
 * active session (the panel would stop drawing with "Execution exceeded its
 * memory limit").
 */
function extractImagesInto(
  byPath: Map<string, ReadImageItem>,
  messages: any[],
  directory: string,
  limit: number,
): void {
  for (const msg of messages) {
    const items = (msg && (msg.content ?? msg.parts)) || [];
    if (!Array.isArray(items)) continue;

    for (const part of items) {
      if (!part || part.type !== "tool") continue;
      if (part.name !== "read" && part.tool !== "read") continue;

      const input =
        (part.state && part.state.input) ?? part.input ?? part.args ?? {};
      const raw = input.filePath ?? input.file_path ?? input.path;
      if (typeof raw !== "string" || !getMime(raw)) continue;

      // Cap the kept images: each data URL is ~200 KB, so an unbounded list in
      // an image-heavy session would blow the VM's 64 MiB heap. Messages are
      // newest-first, so stopping here keeps the most recent images.
      if (byPath.size >= limit) return;

      const fullPath = resolvePath(directory, raw);
      const existing = byPath.get(fullPath);
      const dataUrl = extractDataUrlFromPart(part) ?? existing?.dataUrl;
      byPath.set(fullPath, { path: fullPath, dataUrl });
    }
  }
}

function messagesOf(json: any): any[] {
  if (Array.isArray(json)) return json;
  if (json && Array.isArray(json.data)) return json.data;
  return [];
}

function fileNameOf(p: string): string {
  const i = p.lastIndexOf("/");
  return i === -1 ? p : p.slice(i + 1);
}

// ---------------------------------------------------------------------------
// Window half
// ---------------------------------------------------------------------------

module.exports = plugin.defineWindow((ctx) => {
  const Sessions = ctx.GetService("Sessions");
  const Server = ctx.GetService("Server");
  const Layout = ctx.GetService("Layout");
  const Dialog = ctx.GetService("Dialog");
  const Images = ctx.GetService("Images");
  const Contracts = ctx.GetService("Contracts");

  // ---------------------------------------------------------------- state

  const cache = new Map<string, MessageEntry>();
  const fetched = new Map<
    string,
    { status: "loading" | "ready" | "failed"; dataUrl?: string }
  >();
  const autoOpened = new Set<string>();
  const scanning = new Set<string>();
  const dirty = new Set<string>();

  let lightbox: {
    sessionId: string;
    directory: string;
    items: ReadImageItem[];
    index: number;
  } | null = null;
  let scanHandle: any = null;
  let stampSeq = 0;
  let pillContribution: any = null;

  const cacheChanged = ctx.CreateSignal();
  const fetchChanged = ctx.CreateSignal();
  const lightboxChanged = ctx.CreateSignal();

  // Carry the auto-open keys across a hot reload.
  ctx.BindHotState(
    () => ({ autoOpened: [...autoOpened] }),
    (state: any) => {
      if (state && Array.isArray(state.autoOpened)) {
        autoOpened.clear();
        for (const key of state.autoOpened) autoOpened.add(String(key));
      }
    },
  );

  // ------------------------------------------------------------- plumbing

  function serverIdFor(sessionId: string): string | undefined {
    const session = Sessions.Get(sessionId);
    return session && session.serverId ? session.serverId : undefined;
  }

  function notifyCache() {
    cacheChanged.Fire();
    if (pillContribution) pillContribution.Refresh();
  }

  function itemsFor(sessionId: string): ReadImageItem[] {
    const entry = cache.get(sessionId);
    return entry && entry.status === "ready" ? entry.items : [];
  }

  function ensureFetch(path: string, server?: string) {
    const current = fetched.get(path);
    if (current && (current.status === "ready" || current.status === "loading"))
      return;

    fetched.set(path, { status: "loading" });
    fetchChanged.Fire();

    task.spawn(async () => {
      try {
        const res = await Server.RpcAsync(
          RPC_ID,
          "readImage",
          { path },
          server ? { server } : undefined,
        );
        const dataUrl =
          res.ok && res.json && typeof res.json.dataUrl === "string"
            ? res.json.dataUrl
            : undefined;
        fetched.set(path, dataUrl ? { status: "ready", dataUrl } : { status: "failed" });
      } catch {
        fetched.set(path, { status: "failed" });
      }
      fetchChanged.Fire();
    });
  }

  function ensureFetchesFor(sessionId: string) {
    const server = serverIdFor(sessionId);
    for (const item of itemsFor(sessionId)) {
      if (item.dataUrl) continue;
      const current = fetched.get(item.path);
      if (current && (current.status === "ready" || current.status === "loading"))
        continue;
      // A direct workspace read covers most cases without any RPC.
      if (Images.LoadWorkspace(item.path)) continue;
      ensureFetch(item.path, server);
    }
  }

  function scanSession(sessionId: string) {
    if (scanning.has(sessionId)) {
      dirty.add(sessionId);
      return;
    }
    scanning.add(sessionId);

    const session = Sessions.Get(sessionId);
    const directory = (session && session.directory) || "";
    const server = session && session.serverId ? session.serverId : undefined;

    let entry = cache.get(sessionId);
    if (!entry) {
      entry = {
        status: "loading",
        items: [],
        directory,
        stamp: ++stampSeq,
      };
      cache.set(sessionId, entry);
    }
    entry.status = "loading";
    entry.directory = directory || entry.directory;
    const scanDirectory = entry.directory;
    notifyCache();

    task.spawn(async () => {
      let ok = true;
      let error = "";
      // Only the small extracted image list is retained. Each page's message
      // objects are discarded right after extraction, so the VM heap stays
      // small even in a long or active session.
      const itemsByPath = new Map<string, ReadImageItem>();
      let cursor: string | undefined;

      try {
        for (let page = 0; page < MAX_SCAN_PAGES; page++) {
          let path = `/api/session/${encodeURIComponent(sessionId)}/message`;
          if (page === 0) path += `?order=desc&limit=${SCAN_PAGE_LIMIT}`;
          else if (cursor)
            path += `?cursor=${encodeURIComponent(cursor)}&limit=${SCAN_PAGE_LIMIT}`;

          const res = await Server.RequestAsync(
            "GET",
            path,
            undefined,
            server ? { server } : undefined,
          );
          if (!res.ok) {
            ok = false;
            error = res.error || `HTTP ${res.status}`;
            break;
          }

          const body = res.json;
          const messages = messagesOf(body);
          extractImagesInto(itemsByPath, messages, scanDirectory, MAX_IMAGES);
          // `messages`, `body` and `res` fall out of scope here and are
          // collected — the message history is never held in memory.
          if (itemsByPath.size >= MAX_IMAGES) break;

          const next = body && body.cursor && body.cursor.next;
          cursor = typeof next === "string" && next ? next : undefined;
          if (!cursor) break;
        }
      } catch (err: any) {
        ok = false;
        error = String((err && err.message) || err);
      }

      scanning.delete(sessionId);

      const live = cache.get(sessionId);
      if (live) {
        live.stamp = ++stampSeq;
        if (ok) {
          live.status = "ready";
          live.items = [...itemsByPath.values()].slice(0, MAX_IMAGES);
          live.error = undefined;
          ensureFetchesFor(sessionId);
          maybeAutoOpen(sessionId);
        } else {
          live.status = "error";
          live.error = error;
        }
        notifyCache();
      }

      if (dirty.delete(sessionId)) scheduleScan(sessionId);
    });
  }

  function scheduleScan(sessionId: string) {
    if (scanHandle) task.cancel(scanHandle);
    scanHandle = task.delay(SCAN_DEBOUNCE, () => {
      scanHandle = null;
      scanSession(sessionId);
    });
  }

  function maybeAutoOpen(sessionId: string) {
    const items = itemsFor(sessionId);
    if (items.length === 0) return;
    const key = `${sessionId}:${items.length}`;
    if (autoOpened.has(key)) return;
    autoOpened.add(key);
    Layout.OpenPanel("images", { sessionId, mode: "select", background: true });
  }

  // -------------------------------------------------------------- lightbox

  function openLightbox(
    sessionId: string,
    directory: string,
    items: ReadImageItem[],
    index: number,
  ) {
    lightbox = { sessionId, directory, items, index };
    ensureFetchesFor(sessionId);
    Dialog.Open("lightbox", { index: String(index) });
  }

  function stepLightbox(delta: number) {
    if (!lightbox || lightbox.items.length < 2) return;
    const total = lightbox.items.length;
    lightbox.index = (lightbox.index + delta + total) % total;
    lightboxChanged.Fire();
  }

  function closeLightbox() {
    lightbox = null;
    lightboxChanged.Fire();
  }

  function openTab(path: string) {
    const state = lightbox;
    const live = Contracts.Use("browser");
    const api: any = live.State() === "active" ? live.Get() : null;
    if (api && typeof api.openFile === "function" && state) {
      api.openFile(state.sessionId, path);
      return;
    }
    // Fallback: the server half opens the file with Preview / Quick Look.
    const server = state ? serverIdFor(state.sessionId) : undefined;
    task.spawn(async () => {
      try {
        await Server.RpcAsync(
          RPC_ID,
          "openImage",
          { path, mode: "preview" },
          server ? { server } : undefined,
        );
      } catch {
        // The RPC reports its own errors; nothing else to do here.
      }
    });
  }

  // ----------------------------------------------------------- UI builders

  const CARD_STYLE = Object.freeze({
    w: "full",
    radius: 8,
    border: "border-weak",
    clip: true,
    cursor: "zoom-in",
  });
  const NAME_STYLE = Object.freeze({
    size: 12,
    color: "text-weak",
    px: 10,
    py: 6,
    truncate: true,
  });
  const PLACEHOLDER_STYLE = Object.freeze({
    size: 12,
    color: "text-weak",
    px: 12,
    py: 12,
    wrap: true,
  });

  /**
   * Resolve an item's image source without reading its load state.
   * Priority: the data URL carried by the tool part, then a data URL fetched
   * over RPC, then the file read straight from disk inside the workspace.
   */
  function resolveImage(item: ReadImageItem): { image: any; kind: string } {
    let src: string | undefined = item.dataUrl;
    if (!src) {
      const fetchedEntry = fetched.get(item.path);
      if (fetchedEntry && fetchedEntry.status === "ready") src = fetchedEntry.dataUrl;
    }
    if (src) return { image: Images.Load(src), kind: "src" };
    const workspace = Images.LoadWorkspace(item.path);
    if (workspace) return { image: workspace, kind: "ws" };
    return { image: null, kind: "none" };
  }

  /**
   * A version tag for one item's image state.
   *
   * This MUST be called from the render callback body, outside any
   * `view.Memo`: reading `Images.State` there records the reactive dependency,
   * so the host redraws when the image lands or fails and the caller's memo
   * version changes — which is what rebuilds `ui.image` with its real size.
   * A `view.Memo` nested inside another memo is never re-evaluated (the outer
   * memo short-circuits on an unchanged version), so the image node would stay
   * stuck at zero height in its loading state and render as blank space.
   */
  function imageStateTag(item: ReadImageItem): string {
    const resolved = resolveImage(item);
    if (!resolved.image) {
      const fetchedEntry = fetched.get(item.path);
      return fetchedEntry && fetchedEntry.status === "loading"
        ? "none:loading"
        : "none:missing";
    }
    return `${resolved.kind}:${Images.State(resolved.image).status}`;
  }

  /**
   * Build the image-area node. It carries no memo of its own — the caller's
   * memo (whose version includes `imageStateTag`) is what drives rebuilds.
   */
  function imageAreaNode(
    item: ReadImageItem,
    maxH: number,
    preview: boolean,
    paneWidth: number,
    fillHeight: boolean,
  ) {
    const name = fileNameOf(item.path);
    const resolved = resolveImage(item);
    if (!resolved.image) {
      const fetchedEntry = fetched.get(item.path);
      if (fetchedEntry && fetchedEntry.status === "loading") {
        return ui.text(`Loading ${name}...`, PLACEHOLDER_STYLE);
      }
      return ui.text(`File unavailable on disk (${name})`, PLACEHOLDER_STYLE);
    }
    const state = Images.State(resolved.image);
    if (state.status === "failed") {
      return ui.text(`Could not load ${name}`, PLACEHOLDER_STYLE);
    }

    // ui.image only falls back to the image's own size when NEITHER w nor h is
    // given. Giving w alone leaves h at 0, so the image renders blank (and the
    // card collapses to just its filename). So we always set an explicit h:
    //  - lightbox (fillHeight): fill the area's height, letterbox via contain;
    //  - panel: aspect-preserving height from the loaded dimensions so the
    //    image fills the card's width, capped at maxH. While still loading we
    //    use maxH so the placeholder has a visible box.
    let h: number | "full";
    if (fillHeight) {
      h = "full";
    } else if (state.status === "loaded" && state.width && state.height) {
      const width = Math.max((paneWidth || 320) - 24, 80);
      h = Math.min(Math.round((width * state.height) / state.width), maxH);
    } else {
      h = maxH;
    }

    return ui.image({
      image: resolved.image,
      w: "full",
      h,
      fit: "contain",
      placeholder: "surface-2",
      preview,
      label: name,
    });
  }

  function renderPanel(view: any, props: any) {
    const entry = cache.get(props.sessionId);
    const emptyStyle = { w: "full", h: "full", pad: 12 };

    if (!entry || (entry.status === "loading" && entry.items.length === 0)) {
      return ui.col(emptyStyle, [
        ui.text("Loading images…", { size: 13, color: "text-weak" }),
      ]);
    }

    if (entry.status === "error") {
      return ui.col(emptyStyle, [
        ui.text("Could not read this session's messages.", {
          size: 13,
          color: "status-danger",
        }),
        ui.text(entry.error || "", PLACEHOLDER_STYLE),
      ]);
    }

    const items = entry.items;
    if (items.length === 0) {
      return ui.col(emptyStyle, [
        ui.text("No images read in this session yet.", {
          size: 13,
          color: "text-weak",
        }),
      ]);
    }

    // Read every image's state HERE, in the render callback body (outside the
    // memo), so the host tracks Images.State and the memo version below changes
    // when an image lands or fails. Without this the memo stays cached and the
    // ui.image node never rebuilds with its real size — it renders blank.
    const tags = items.map((item) => imageStateTag(item));
    const version = `${props.sessionId}:${entry.stamp}:${entry.status}:${
      fetchChanged.Version()
    }:${tags.join("|")}`;

    return view.Memo("panel", version, () =>
      ui.col(
        { w: "full", h: "full", pad: 12, gap: 12, scrollY: true },
        items.map((item, index) =>
          ui.col(
            CARD_STYLE,
            {
              key: `card:${index}:${item.path}`,
              onPress: view.Handler(() =>
                openLightbox(props.sessionId, props.directory, items, index),
              ),
            },
            [
              imageAreaNode(item, 420, false, props.width, false),
              ui.text(fileNameOf(item.path), NAME_STYLE),
            ],
          ),
        ),
      ),
    );
  }

  function renderLightbox(view: any, _props: any) {
    const state = lightbox;
    if (!state || state.items.length === 0) return null;

    const total = state.items.length;
    const index = Math.min(Math.max(state.index, 0), total - 1);
    const item = state.items[index];
    const name = fileNameOf(item.path);

    // Read the image's state in the callback body (outside the memo) so the
    // memo rebuilds when the image lands — same reason as in renderPanel.
    const version = `${lightboxChanged.Version()}:${fetchChanged.Version()}:${imageStateTag(item)}`;

    return view.Memo("lightbox", version, () => {
      const controls: any[] = [];
      if (total > 1) {
        controls.push(
          ui.button({
            text: "← Prev",
            size: "small",
            onPress: view.Handler(() => stepLightbox(-1)),
          }),
        );
        controls.push(
          ui.button({
            text: "Next →",
            size: "small",
            onPress: view.Handler(() => stepLightbox(1)),
          }),
        );
      }

      return ui.frame(
        {
          w: "full",
          h: "full",
          direction: "col",
          gap: 12,
          keys: ["ArrowLeft", "ArrowRight"],
          onKey: view.Handler((event: any) => {
            if (event.keyName === "ArrowLeft") stepLightbox(-1);
            else if (event.keyName === "ArrowRight") stepLightbox(1);
          }),
        },
        [
          ui.dialogHeader({ title: `${name} (${index + 1} / ${total})` }),
          ui.col(
            { w: "full", grow: 1, fill: "surface-1", radius: 8, center: true, clip: true },
            [imageAreaNode(item, 480, true, 0, true)],
          ),
          ui.row({ w: "full", gap: 8, align: "center" }, [
            ui.text(item.path, { size: 12, color: "text-weak", wrap: true, grow: 1 }),
            ...controls,
            ui.button({
              text: "Open Tab",
              size: "small",
              onPress: view.Handler(() => openTab(item.path)),
            }),
          ]),
        ],
      );
    });
  }

  // --------------------------------------------------------- contributions

  ctx.AddPanel({
    id: "images",
    title: "Read Images",
    description: "Images read with the read tool in this session",
    icon: "image",
    fallback: true,
    mobile: { title: "Read Images", order: 40, kind: "menu", icon: "image" },
    render: renderPanel,
    onFocus: (props: any) => {
      if (!cache.has(props.sessionId)) scheduleScan(props.sessionId);
      else ensureFetchesFor(props.sessionId);
    },
  });

  ctx.AddCommand({
    id: "toggle",
    title: "Toggle Read Images Panel",
    description: "Show or hide the images read in this session",
    keywords: "read images picture",
    bind: "mod+shift+i",
    section: "session",
    requiresSession: true,
    run: () => {
      Layout.TogglePanel("images");
    },
  });

  ctx.AddMenuItem({
    menu: "session.panel",
    id: "read-images",
    title: "Read Images",
    icon: "image",
    keybind: "read-images-gui.toggle",
    detail: (sessionId: string) => {
      const entry = cache.get(sessionId);
      if (!entry || entry.status !== "ready" || entry.items.length === 0)
        return undefined;
      const count = entry.items.length;
      return `${count} image${count === 1 ? "" : "s"} read`;
    },
    opened: (sessionId: string) =>
      Layout.PanelState("images", sessionId) !== "closed",
    run: (target?: string) => {
      Layout.OpenPanel("images", target ? { sessionId: target, mode: "select" } : { mode: "select" });
    },
  });

  pillContribution = ctx.AddComposerPill({
    id: "read-images",
    show: (props: any) => {
      const entry = cache.get(props.sessionId);
      if (!entry || entry.status !== "ready" || entry.items.length === 0)
        return undefined;
      const count = entry.items.length;
      return {
        label: `${count} image${count === 1 ? "" : "s"} read`,
        icon: "image",
        title: "Images read in this session",
      };
    },
    run: (props: any) => {
      Layout.OpenPanel("images", { sessionId: props.sessionId, mode: "select" });
    },
  });

  ctx.AddDialog({
    id: "lightbox",
    size: "large",
    render: renderLightbox,
    onDismiss: closeLightbox,
  });

  // -------------------------------------------------------------- triggers

  Sessions.Changed.Connect((session: any) => {
    const routed = Sessions.Routed();
    if (session && routed && session.id === routed.id) scheduleScan(session.id);
  });

  Sessions.RoutedChanged.Connect(() => {
    const routed = Sessions.Routed();
    if (routed) scheduleScan(routed.id);
  });

  // Best effort: refresh as message content lands and when a turn goes idle.
  Server.OnEvent("session.message").Connect(() => {
    const routed = Sessions.Routed();
    if (routed) scheduleScan(routed.id);
  });

  Server.OnEvent("session.idle").Connect(() => {
    const routed = Sessions.Routed();
    if (routed) scheduleScan(routed.id);
  });

  const initial = Sessions.Routed();
  if (initial) scheduleScan(initial.id);
});