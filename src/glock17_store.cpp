// glock17_store.asi : tells scripts\glock17_preview.luau which guns the gun store displays, where it moves them and what they wear.
// The store makes its display guns far below its camera and lifts the chosen one with a deferred move that no position native shows,
// so this listens to four of the store's own native calls. It only listens: arguments, results and game data stay as they are.
// Read in the 1.0.2.1 executable on 30/12/2026 (first bytes checked by VISE, another game version = plugin not loaded):
//   _GET_MODIFIER_KEYS_OF_OBJECT               (gun, list out)   asked for every display gun right after it is made
//   _ADD_WEAPON_OBJECT_COMPONENTS              (gun, list)       a part, colour or wrap is put on
//   _SET_ENTITY_COORDS_NO_OFFSET_DEFERRED      (entity, x y z ..)
//   _ADD_ENTITY_TO_ENTITY_MASK_WITH_INTENSITY  (entity, profile, strength)   what is in the mask stays sharp on the dark background
// Script list: count at +8, bytes per entry at +16, entries from +40, item id first; the game itself takes 40 at most.
// Event "glock17:store", a text: "gun ID" | "at ID x y z" | "all ID HEX HEX .." | "add ID HEX HEX .." | "mask ID profile strength"   (ID = the handle's 16 bytes in hex)
#include <windows.h>
#include <stdio.h>
#include <string.h>
#include <vise.h>

struct Call { uint64_t* args; uint64_t* result; int32_t argc; };       // what the game hands to every native
typedef void (*Native)(Call*);
struct Gun { uint64_t handle[2]; float at[3]; char id[33]; uint64_t used; };

static const vise_host_api_v1* host;
static Native real_keys, real_add, real_move, real_mask;
static Gun guns[256]; static uint64_t uses;                           // display guns; the one not touched for longest is overwritten
static SRWLOCK lock = SRWLOCK_INIT;

static vise_str_view_t text(const char* s) { return {s, strlen(s)}; }
static void send(const char* words) {
    char json[560]; snprintf(json, sizeof json, "\"%s\"", words);      // hex, digits and spaces only: nothing to escape
    host->emit_event(host->ctx, text("glock17:store"), text(json), VISE_EVENT_EMIT_DEFERRED);
}
static void name_of(const uint64_t* h, char* id) {
    for (int i = 0; i < 16; i++) snprintf(id + 2 * i, 3, "%02X", ((const uint8_t*)h)[i]);
}
static bool peek(const void* from, void* to, size_t n) {               // a bad address is an answer here, not a fault in vise.log
    SIZE_T got = 0; return from && ReadProcessMemory(GetCurrentProcess(), from, to, n, &got) && got == n;
}
static Gun* find(const uint64_t* h) {
    for (Gun& g : guns) if (h[0] && g.handle[0] == h[0] && g.handle[1] == h[1]) return &g;
    return nullptr;
}
static bool id_of(const uint64_t* h, char* id) {
    AcquireSRWLockShared(&lock); const Gun* g = find(h); if (g) memcpy(id, g->id, 33); ReleaseSRWLockShared(&lock); return g != nullptr;
}
static void tell_items(const char* how, const char* id, const uint8_t* list) {
    uint8_t head[20]; uint32_t count, step;
    if (!peek(list, head, sizeof head)) return;
    memcpy(&count, head + 8, 4); memcpy(&step, head + 16, 4);
    if (!count || count > 40 || step < 4 || step > 256) return;
    char words[480]; int n = snprintf(words, sizeof words, "%s %s", how, id);
    for (uint32_t i = 0, item; i < count; i++) {
        if (!peek(list + 40 + (size_t)i * step, &item, 4)) return;
        n += snprintf(words + n, sizeof words - n, " %08X", item);     // 4 + 33 + 40 * 9 characters at most
    }
    send(words);
}

static void on_keys(Call* c) {
    uint64_t h[2] = {}; void* out = nullptr; char id[33] = ""; bool fresh = false;
    if (c->argc >= 3) { memcpy(h, c->args, 16); out = (void*)c->args[2]; }
    if (h[0]) {
        AcquireSRWLockExclusive(&lock);
        Gun* g = find(h);
        if (!g) {
            g = guns; for (Gun& o : guns) if (o.used < g->used) g = &o;
            *g = {}; memcpy(g->handle, h, 16); fresh = true;
            name_of(h, g->id);
        }
        g->used = ++uses; memcpy(id, g->id, 33);
        ReleaseSRWLockExclusive(&lock);
    }
    if (fresh) { char words[48]; snprintf(words, sizeof words, "gun %s", id); send(words); }
    real_keys(c);
    const uint8_t* list = nullptr;
    if (id[0] && (*c->result & 0xFF) && peek(out, &list, 8)) tell_items("all", id, list);
}
static void on_add(Call* c) {
    char id[33];
    if (c->argc >= 3 && id_of(c->args, id)) tell_items("add", id, (const uint8_t*)c->args[2]);
    real_add(c);
}
static void on_move(Call* c) {
    if (c->argc >= 4) {
        float to[3]; char id[33]; bool moved = false;
        memcpy(to, c->args + 2, sizeof to);
        AcquireSRWLockExclusive(&lock);
        Gun* g = find(c->args);
        if (g) g->used = ++uses;
        if (g && memcmp(g->at, to, sizeof to)) { memcpy(g->at, to, sizeof to); memcpy(id, g->id, 33); moved = true; }
        ReleaseSRWLockExclusive(&lock);
        if (moved) { char words[140]; if (snprintf(words, sizeof words, "at %s %.4f %.4f %.4f", id, to[0], to[1], to[2]) < (int)sizeof words) send(words); }
    }
    real_move(c);
}
static void on_mask(Call* c) {                                         // told for every entity: it can come before the gun is known
    if (c->argc >= 4 && c->args[0]) {
        char id[33], words[100]; float strength; memcpy(&strength, c->args + 3, 4); name_of(c->args, id);
        if (snprintf(words, sizeof words, "mask %s %d %.3f", id, (int)(int32_t)c->args[2], strength) < (int)sizeof words) send(words);
    }
    real_mask(c);
}

VISE_PLUGIN_ENTRY(const vise_host_api_v1* h, vise_plugin_info_v1* info) {
    if (!h || h->abi_major != 1 || h->abi_minor < 6) return VISE_ERR_ABI_MISMATCH;   // 1.6 = first one with hooks
    if (!info) return VISE_ERR_INVALID_ARG;
    host = h;
    *info = {sizeof *info, 1, 6, text("glock17_store"), text("0.2.1"), text("Vausito")};
    static const uint8_t LISTS[] = {0x56, 0x57, 0x48, 0x83, 0xEC, 0x38, 0x83, 0x79, 0x10, 0x00, 0x48, 0x89, 0xCE, 0x78};
    static const uint8_t MOVES[] = {0x56, 0x57, 0x48, 0x83, 0xEC, 0x58, 0x83, 0x79, 0x10, 0x00, 0x48, 0x89, 0xCE, 0x78};
    const vise_hook_desc_v1 hooks[] = {
        {sizeof(vise_hook_desc_v1), 0, 0x4A848B0, (void*)on_keys, (void**)&real_keys, LISTS, sizeof LISTS, 0},
        {sizeof(vise_hook_desc_v1), 0, 0x4A7E7C0, (void*)on_add, (void**)&real_add, LISTS, sizeof LISTS, 0},
        {sizeof(vise_hook_desc_v1), 0, 0x3CD7220, (void*)on_move, (void**)&real_move, MOVES, sizeof MOVES, 0},
        {sizeof(vise_hook_desc_v1), 0, 0x3C04770, (void*)on_mask, (void**)&real_mask, LISTS, sizeof LISTS, 0},
    };
    for (const auto& d : hooks) {
        vise_handle_t handle = {};
        const vise_status_t st = h->register_hook(h->ctx, &d, &handle);
        if (st != VISE_OK) {
            char m[120]; snprintf(m, sizeof m, "glock17_store: hook at 0x%llX refused (%d), the store keeps the stock look", (unsigned long long)d.target_rva, (int)st);
            h->log(h->ctx, VISE_LOG_WARN, text(m)); return st;         // VISE takes back the hooks already made
        }
    }
    h->log(h->ctx, VISE_LOG_INFO, text("glock17_store: listening to the gun store"));
    return VISE_OK;
}
VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1*) {}                       // VISE removes the hooks before this
