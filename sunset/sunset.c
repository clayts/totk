// Finds what turns the screen white at sunset. The game decides how strong the sun's lens flare is by drawing one point
// into two 1x1 textures (is the sun hidden, by the depth buffer); the vertex shaders of the flare's quads read it. F8
// steps through tests that change one part of that each; the green squares at the top left of the picture count them.
// Each frame's value and 32 texels of its picture are read back, and sunset/results.txt says per test how many frames
// were white and which values they had.
#include <math.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

#include "host.h"
#include "input.h"
#include "nvn_api.h"
#include "vk.h"
#include "vk_exec.h"
#include "platform/platform.h"

enum { AS_IS = 1, NO_FLARE, FIXED_VALUE, BARRIERS, NTESTS = BARRIERS };
static const char *const test_name[NTESTS + 1] = {
    "", "unchanged", "no lens flare", "sun always counted as visible", "a full barrier before each of the draws"};
static volatile int test = AS_IS;

// ---- which shaders

enum { OTHER = 1, SUN_VISIBLE, FLARE };
static const uint64_t flare_vs[] = {0x3dfae6b44878d8ec, 0x05229cbdb82eb79b, 0x90db0a217615c64e};
static struct { const GfxShader *s; int kind; } known[1 << 14];

static FILE *frames_f;

// By the hash of the SPIR-V, as the frame dump names shaders
static int kind_of(const GfxShader *s) {
    enum { N = sizeof known / sizeof *known };
    uint32_t at = (uint32_t)((uintptr_t)s >> 4) * 2654435761u >> 18;
    int free_slots = 64;
    for (; known[at].s && --free_slots; at = (at + 1) % N)
        if (known[at].s == s) return known[at].kind;
    uint64_t words = 0, h = 0xcbf29ce484222325;
    const uint8_t *b = (const uint8_t *)gfx_shader_spirv(s, &words);
    for (uint64_t i = 0; b && i < words * 4; i++) h = (h ^ b[i]) * 0x100000001b3;
    int kind = h == 0xa704731ac562b53c ? SUN_VISIBLE : OTHER;
    for (size_t i = 0; i < sizeof flare_vs / sizeof *flare_vs; i++)
        if (h == flare_vs[i]) kind = FLARE;
    if (kind != OTHER) {
        const uint8_t *id = gfx_shader_input_id(s);
        char hex[17];
        for (int i = 0; i < 8; i++) snprintf(hex + 2 * i, 3, "%02x", id[i]);
        rt_log("sunset: %s vertex shader %016llx is skip_vs id %s", kind == FLARE ? "flare" : "sun visibility",
               (unsigned long long)h, hex);
    }
    known[at].s = s, known[at].kind = kind;
    return kind;
}

// ---- what each frame had

typedef struct { float value[2][4]; uint8_t picture[32][4]; } Read;
#define SLOTS 32
static struct { uint64_t frame; int test, flares, has_value, has_picture; } slot[SLOTS];
static VkBuffer buf;
static VmaAllocation alloc;
static Read *reads;   // slot[i]'s, written by the GPU
static struct {
    uint64_t frames, white, flares;
    struct { uint64_t n, bad; float lo[8], hi[8]; } v[2];   // values of the frames that were not white, and were
} total[NTESTS + 1];

static void write_results(void) {
    FILE *f = fopen("sunset/results.part", "w");
    if (!f) return;
    for (int t = 1; t <= NTESTS; t++) {
        fprintf(f, "%d %s: %llu frames, %llu with the flare, %llu white\n", t, test_name[t],
                (unsigned long long)total[t].frames, (unsigned long long)total[t].flares, (unsigned long long)total[t].white);
        for (int w = 0; w < 2; w++) {
            if (!total[t].v[w].n) continue;
            fprintf(f, "    %s:", w ? "white" : "other");
            for (int i = 0; i < 8; i++) fprintf(f, " %g..%g", total[t].v[w].lo[i], total[t].v[w].hi[i]);
            fprintf(f, ", %llu not a number\n", (unsigned long long)total[t].v[w].bad);
        }
    }
    fclose(f);
    rename("sunset/results.part", "sunset/results.txt");
}

static void count(int i) {
    if (!slot[i].has_picture) return;
    vmaInvalidateAllocation(vk_ctx()->vma, alloc, (VkDeviceSize)i * sizeof(Read), sizeof(Read));
    const Read *r = &reads[i];
    int white = 0, t = slot[i].test;
    for (int k = 0; k < 32; k++) white += r->picture[k][0] > 224 && r->picture[k][1] > 224 && r->picture[k][2] > 224;
    int w = white >= 16;
    total[t].frames++, total[t].white += w, total[t].flares += slot[i].flares > 0;
    fprintf(frames_f, "%llu,%d,%d,%d", (unsigned long long)slot[i].frame, t, white, slot[i].flares);
    if (slot[i].has_value) {
        int bad = 0;
        for (int k = 0; k < 8; k++) {
            float x = r->value[k / 4][k % 4];
            fprintf(frames_f, ",%.9g", x);
            if (!isfinite(x)) { bad = 1; continue; }
            if (!total[t].v[w].n || x < total[t].v[w].lo[k]) total[t].v[w].lo[k] = x;
            if (!total[t].v[w].n || x > total[t].v[w].hi[k]) total[t].v[w].hi[k] = x;
        }
        total[t].v[w].n++, total[t].v[w].bad += bad;
    }
    fputc('\n', frames_f);
    if (slot[i].frame % 30 == 0) fflush(frames_f), write_results();
}

static uint64_t frame = SLOTS;   // ends with the pass that draws the picture

// The slot of the frame being recorded; what the GPU left in it for the frame SLOTS before is counted first
static int now(void) {
    uint64_t f = frame;
    int i = (int)(f % SLOTS);
    if (slot[i].frame != f) {
        count(i);
        memset(&slot[i], 0, sizeof slot[i]);
        slot[i].frame = f, slot[i].test = test;
    }
    return i;
}

static void read_back(VkExec *ex, const VkImage *img, int nimg, const VkBufferImageCopy *r, uint32_t nr) {
    VkMemoryBarrier2 mb = {.sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER_2,
                           .srcStageMask = VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT, .srcAccessMask = VK_ACCESS_2_MEMORY_WRITE_BIT,
                           .dstStageMask = VK_PIPELINE_STAGE_2_COPY_BIT, .dstAccessMask = VK_ACCESS_2_TRANSFER_READ_BIT};
    VkDependencyInfo di = {.sType = VK_STRUCTURE_TYPE_DEPENDENCY_INFO, .memoryBarrierCount = 1, .pMemoryBarriers = &mb};
    vkCmdPipelineBarrier2(ex->cb, &di);
    for (int i = 0; i < nimg; i++)
        vkCmdCopyImageToBuffer(ex->cb, img[i], VK_IMAGE_LAYOUT_GENERAL, buf, nimg == 1 ? nr : 1, &r[i]);
    mb.srcStageMask = VK_PIPELINE_STAGE_2_COPY_BIT, mb.srcAccessMask = VK_ACCESS_2_TRANSFER_WRITE_BIT;
    mb.dstStageMask = VK_PIPELINE_STAGE_2_HOST_BIT, mb.dstAccessMask = VK_ACCESS_2_HOST_READ_BIT;
    vkCmdPipelineBarrier2(ex->cb, &di);
    ex->recorded += 2 + nimg;
}

// ---- called by the replay

static void watch_key(void *arg) {
    (void)arg;
    for (int was = 0;; plat_sleep_ms(10)) {
        int down = input_flight_key();
        if (down && !was) {
            test = test % NTESTS + 1;
            rt_log("sunset: test %d, %s", test, test_name[test]);
        }
        was = down;
    }
}

static void start(void) {
    VkBufferCreateInfo bi = {.sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = SLOTS * sizeof(Read),
                             .usage = VK_BUFFER_USAGE_TRANSFER_DST_BIT};
    VmaAllocationCreateInfo ai = {.usage = VMA_MEMORY_USAGE_AUTO,
                                  .flags = VMA_ALLOCATION_CREATE_HOST_ACCESS_RANDOM_BIT | VMA_ALLOCATION_CREATE_MAPPED_BIT};
    VmaAllocationInfo info;
    if (vmaCreateBuffer(vk_ctx()->vma, &bi, &ai, &buf, &alloc, &info) != VK_SUCCESS) rt_fatal("sunset: no buffer");
    reads = info.pMappedData;
    if (!(frames_f = fopen("sunset/frames.csv", "w"))) rt_fatal("sunset: cannot write sunset/frames.csv");
    fputs("frame,test,white points of 32,flare draws,value 1 (4),value 2 (4)\n", frames_f);
    if (!plat_thread_spawn(watch_key, NULL, "sunset key", 0)) rt_fatal("sunset: no thread for the key");
}

static VkImage value_img[2];   // the 1x1 textures, for the pass that reads them
static int flares;             // flare draws in the open pass

// Before a draw is recorded, in its pass. 1: leave it out.
int sunset_draw(VkExec *ex, const GfxShader *vs) {
    if (!reads) start();
    int kind = kind_of(vs);
    if (kind == OTHER) return 0;
    int t = slot[now()].test;
    if (kind == FLARE) {
        if (t == NO_FLARE) return 1;
        if (t == BARRIERS) {
            int n = flares;   // the pass goes on
            flares = 0;
            vk_exec_pass_end(ex);
            vk_exec_pass_begin(ex);
            flares = n;
        }
        flares++;
        return 0;
    }
    value_img[0] = ex->color[0].image, value_img[1] = ex->color[1].image;
    if (t == BARRIERS || t == FIXED_VALUE) vk_exec_pass_end(ex);
    if (t == FIXED_VALUE) {
        vk_exec_barrier(ex);
        for (int i = 0; i < 2; i++) {
            if (!value_img[i]) continue;
            VkClearColorValue c = {.float32 = {i ? 0 : 1, i ? 0 : 1.015f, 0, i ? 0 : 1}};
            VkImageSubresourceRange all = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1};
            vkCmdClearColorImage(ex->cb, value_img[i], VK_IMAGE_LAYOUT_GENERAL, &c, 1, &all);
            ex->recorded++;
        }
    }
    if (!ex->in_pass) vk_exec_pass_begin(ex);
    return t == FIXED_VALUE;
}

static int is_picture(const VkExec *ex) {
    return reads && ex->color[0].image && ex->pass_w >= 1024 && ex->pass_h >= 576 &&
           (ex->pass_color[0] == VK_FORMAT_R8G8B8A8_SRGB || ex->pass_color[0] == VK_FORMAT_B8G8R8A8_SRGB);
}

// Right before vkCmdEndRendering: one square for each test up to the current one
void sunset_pass_ending(VkExec *ex) {
    if (!is_picture(ex)) return;
    int t = slot[now()].test;
    VkClearAttachment c = {.aspectMask = VK_IMAGE_ASPECT_COLOR_BIT, .clearValue.color.float32 = {0, .5f, 0, 1}};
    VkClearRect r[NTESTS];
    uint32_t u = ex->pass_h / 45;
    for (int i = 0; i < t; i++) r[i] = (VkClearRect){.rect = {{(int32_t)(u + (uint32_t)i * u * 2), (int32_t)u}, {u, u}}, .layerCount = 1};
    vkCmdClearAttachments(ex->cb, 1, &c, (uint32_t)t, r);
    ex->recorded++;
}

// Right after it
void sunset_pass_ended(VkExec *ex) {
    if (flares) {
        int i = now(), n = value_img[0] ? value_img[1] ? 2 : 1 : 0;
        slot[i].flares += flares, flares = 0;
        VkBufferImageCopy r[2];
        for (int k = 0; k < 2; k++)
            r[k] = (VkBufferImageCopy){.bufferOffset = (VkDeviceSize)i * sizeof(Read) + offsetof(Read, value[k]),
                                       .imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1}, .imageExtent = {1, 1, 1}};
        if (n == 2) read_back(ex, value_img, 2, r, 1), slot[i].has_value = 1;
        value_img[0] = value_img[1] = VK_NULL_HANDLE;
    }
    if (is_picture(ex)) {
        int i = now();
        VkBufferImageCopy r[32];
        for (int k = 0; k < 32; k++)
            r[k] = (VkBufferImageCopy){.bufferOffset = (VkDeviceSize)i * sizeof(Read) + offsetof(Read, picture[k]),
                                       .imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, ex->color[0].level, ex->color[0].base_layer, 1},
                                       .imageOffset = {(int32_t)(ex->pass_w * (uint32_t)(2 * (k % 8) + 1) / 16),
                                                       (int32_t)(ex->pass_h * (uint32_t)(2 * (k / 8) + 1) / 8), 0},
                                       .imageExtent = {1, 1, 1}};
        read_back(ex, &ex->color[0].image, 1, r, 32);
        slot[i].has_picture = 1, frame++;
    }
}
