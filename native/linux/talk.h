// Between an extension, the web and what Linux runs for it.
#pragma once
#include "bytes.h"
#include <stdint.h>

#define MOST_CAME (4u << 20)
// All of it is written out for the program each time that it starts.
#define MOST_IN_ALL (16u << 20)
// A private file, at its beginning, for the input of a child. The caller closes it.
int bloodcast_input(const void *bytes, size_t len);
// The same request for an extension, without redirects. The four parts are URL, method, headers and body.
// A 2xx status means success, zero means the transfer failed.
typedef void (*Fetched)(Text *, int, void *);
void bloodcast_fetch_for(char *const parts[], size_t most, Fetched done, void *data);
// The same with files for a body: after the four parts, in place of the body, come the folder of the extension and four for each
// piece (sent.h), `count` in all.
void bloodcast_send_for(char *const parts[], size_t count, size_t most, Fetched done, void *data);

typedef struct Tool Tool;
Tool *bloodcast_tool(int folder, const char *input, char **argv, Fetched done, void *data);
void bloodcast_cancel_tool(Tool *tool);
uint64_t bloodcast_follow_extension(int pid, int kept);
uint64_t bloodcast_locked(int folder, int kept, int in, char **argv, char **more);

uint64_t bloodcast_talk_open(void);
void bloodcast_talk_close(uint64_t talk);
uint64_t bloodcast_talk_ready(uint64_t talk);
uint64_t bloodcast_talk_failed(uint64_t talk, uint64_t at);
uint64_t bloodcast_talk_read(uint64_t talk, uint64_t at, uint8_t *out, size_t cap);
void bloodcast_talk_redo(uint64_t talk, uint64_t at);
void bloodcast_talk_send(uint64_t talk, const uint8_t *bytes, size_t len);
void bloodcast_talk_fetch(uint64_t talk, const uint8_t *bytes, size_t len);
void bloodcast_talk_tool(uint64_t talk, const uint8_t *bytes, size_t len);
void bloodcast_talk_script(uint64_t talk, const uint8_t *bytes, size_t len);
uint64_t bloodcast_talk_start(uint64_t talk, const uint8_t *more, size_t more_len, const uint8_t *parts, size_t len, const uint8_t *facts, size_t facts_len);
