pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Your playlists: named lists that mix YouTube songs and files from My Music, played by the
// built-in player. Saved in ~/.config/fuji/playlists.json:
//   [{ id, name, items: [{ kind: "yt" | "local", src, title, artist, thumb, duration }] }]
Singleton {
    id: root

    property var lists: []

    function find(id) {
        return lists.find(l => l.id === id) || null;
    }
    function save(next) {
        lists = next;
        file.setText(JSON.stringify(next, null, 1) + "\n");
    }
    function update(id, change) {
        save(lists.map(l => l.id === id ? change(Object.assign({}, l, { items: l.items.slice() })) : l));
    }

    function create(name) {
        const id = "p" + Date.now().toString(36);
        save(lists.concat([{ id: id, name: name.trim() || "New playlist", items: [] }]));
        return id;
    }
    function rename(id, name) {
        if (name.trim() !== "")
            update(id, l => Object.assign(l, { name: name.trim() }));
    }
    function remove(id) {
        save(lists.filter(l => l.id !== id));
    }

    // Add a song (library song, YouTube result or item); a song already in the list isn't added twice
    function add(id, song) {
        const it = MusicPlayer.itemOf(song);
        update(id, l => {
            if (!l.items.some(x => x.src === it.src))
                l.items.push({ kind: it.kind, src: it.src, title: it.title, artist: it.artist || "", thumb: it.thumb || "", duration: it.duration || 0 });
            return l;
        });
    }
    function has(id, song) {
        const l = find(id);
        const src = MusicPlayer.itemOf(song).src;
        return l !== null && l.items.some(x => x.src === src);
    }
    // In it → out of it; not in it → added. True when it's in it now
    function toggle(id, song) {
        const src = MusicPlayer.itemOf(song).src;
        const l = find(id);
        if (!l)
            return false;
        const i = l.items.findIndex(x => x.src === src);
        if (i >= 0) {
            removeItem(id, i);
            return false;
        }
        add(id, song);
        return true;
    }
    // The playlists a song is in
    function containing(song) {
        const src = MusicPlayer.itemOf(song).src;
        return lists.filter(l => l.items.some(x => x.src === src));
    }

    function removeItem(id, index) {
        update(id, l => { l.items.splice(index, 1); return l; });
    }
    function move(id, from, to) {
        update(id, l => {
            if (to < 0 || to >= l.items.length)
                return l;
            const [it] = l.items.splice(from, 1);
            l.items.splice(to, 0, it);
            return l;
        });
    }

    function play(id, index, shuffled) {
        const l = find(id);
        if (l && l.items.length)
            MusicPlayer.playItems(l.name + (shuffled ? " · shuffle" : ""), l.items, shuffled ? 0 : index, shuffled);
    }

    // A cover for the list: the first YouTube thumbnail in it
    function cover(l) {
        const it = l.items.find(x => x.thumb);
        return it ? it.thumb : "";
    }
    function length(l) {
        const s = l.items.reduce((t, x) => t + (x.duration || 0), 0);
        return s > 0 ? Players.time(s) : "";
    }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/fuji/playlists.json"
        printErrors: false
        onLoaded: {
            try {
                const v = JSON.parse(text());
                root.lists = Array.isArray(v) ? v : [];
            } catch (e) {
                root.lists = [];
            }
        }
    }
}
