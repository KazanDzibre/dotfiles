pragma Singleton

// FileActions.qml — what the island can do with files dropped on it: which
// actions suit them, and the work itself (scripts/file_action.py), one job at a
// time. widgets/DropActions.qml draws the drops; Moments.qml shows the result.

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
  id: root

  // `say` is what the island says while a file is held over the drop, `busy`
  // while it works, `failed` when it couldn't.
  readonly property var actions: ({
      shelf: {
        label: "Shelf",
        glyph: Icons.shelf,
        say: "Keep on the shelf"
      },
      phone: {
        label: "Phone",
        glyph: Icons.phone,
        say: "Send to phone"
      },
      shrink: {
        label: "Shrink",
        glyph: Icons.shrink,
        say: "Make it smaller",
        busy: "Shrinking",
        failed: "Not shrunk"
      },
      jpg: {
        label: "JPG",
        glyph: Icons.convert,
        say: "Turn into a JPG",
        busy: "Converting",
        failed: "Not converted"
      },
      png: {
        label: "PNG",
        glyph: Icons.convert,
        say: "Turn into a PNG",
        busy: "Converting",
        failed: "Not converted"
      },
      gif: {
        label: "GIF",
        glyph: Icons.convert,
        say: "Turn into a GIF",
        busy: "Converting",
        failed: "Not converted"
      },
      zip: {
        label: "Zip",
        glyph: Icons.zip,
        say: "Pack into a zip",
        busy: "Zipping",
        failed: "Not zipped"
      },
      trash: {
        label: "Trash",
        glyph: Icons.trash,
        say: "Move to trash",
        failed: "Not trashed"
      }
    })

  // The files in a drag that are really here: a link dragged out of a browser
  // is not something to zip.
  function localPaths(urls) {
    return Array.from(urls ?? []).map(u => String(u)).filter(u => u.startsWith("file:///")).map(u => decodeURIComponent(u.substring(7))).map(p => p.length > 1 ? p.replace(/\/+$/, "") : p);
  }

  function nameOf(path) {
    return path.substring(path.lastIndexOf("/") + 1);
  }

  function isPicture(path) {
    return /\.(png|jpe?g|webp|bmp|tiff?|heic|avif)$/i.test(path);
  }

  function isVideo(path) {
    return /\.(mp4|mkv|webm|mov|avi|m4v)$/i.test(path);
  }

  // Which drops come out for these files, left to right.
  function actionsFor(paths) {
    const keys = ["shelf"];
    if (Phone.connected)
      keys.push("phone");
    if (paths.every(root.isPicture))
      keys.push("shrink", paths.every(p => /\.jpe?g$/i.test(p)) ? "png" : "jpg");
    else if (paths.every(root.isVideo))
      keys.push("shrink", "gif");
    else
      keys.push("zip");
    keys.push("trash");
    return keys;
  }

  // ------------------------------------------------------------------- work
  property var job: null            // { action, paths, name }
  property var queue: []
  property real progress: 0
  readonly property bool running: job !== null
  readonly property string busyText: job && actions[job.action].busy ? actions[job.action].busy + " " + Math.round(progress * 100) + "%" : ""

  signal finished(var result)       // { paths, name, note, thumb }
  signal trashed(string what)
  signal failed(string what, string why)

  function start(action, paths) {
    if (paths.length === 0)
      return;
    if (action === "shelf") {
      Shelf.addPaths(paths);
      return;
    }
    if (action === "phone") {
      Phone.send(paths);
      return;
    }
    root.queue = root.queue.concat([
      {
        action: action,
        paths: paths,
        name: paths.length === 1 ? root.nameOf(paths[0]) : paths.length + " files"
      }
    ]);
    root.next();
  }

  function next() {
    if (root.job || root.queue.length === 0)
      return;
    root.job = root.queue[0];
    root.queue = root.queue.slice(1);
    root.progress = 0;
    worker.outcome = null;
    worker.cancelled = false;
    worker.command = ["python3", Quickshell.shellPath("scripts/file_action.py"), root.job.action].concat(root.job.paths);
    worker.running = true;
  }

  function cancel() {
    worker.cancelled = true;
    worker.running = false;
  }

  Process {
    id: worker

    property var outcome: null
    property bool cancelled: false

    stdout: SplitParser {
      onRead: line => {
        try {
          const data = JSON.parse(line);
          if (data.progress !== undefined)
            root.progress = data.progress;
          else
            worker.outcome = data;
        } catch (e) {}
      }
    }

    onExited: {
      const job = root.job, outcome = worker.outcome;
      root.job = null;
      if (!job)
        return;
      if (!worker.cancelled) {
        if (outcome && outcome.done) {
          if (job.action === "trash")
            root.trashed(job.name);
          else
            root.finished(outcome.done);
        } else {
          root.failed(root.actions[job.action].failed, outcome && outcome.error ? outcome.error : "Something went wrong");
        }
      }
      root.next();
    }
  }
}
