// Shared helper for the aff3ct harnesses: parsers that take a file name get the fuzz input as a
// scratch file in $TMPDIR (default /tmp), removed again after every input.
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <unistd.h>

struct Scratch_file
{
    std::string path;
    Scratch_file(const uint8_t* data, size_t size)
    {
        const char* dir = getenv("TMPDIR");
        std::string tmpl = std::string(dir && *dir ? dir : "/tmp") + "/aff3ct-fuzz-XXXXXX";
        int fd = mkstemp(&tmpl[0]);
        if (fd < 0) abort();
        size_t off = 0;
        while (off < size)
        {
            ssize_t n = write(fd, data + off, size - off);
            if (n <= 0) abort();
            off += (size_t)n;
        }
        close(fd);
        path = tmpl;
    }
    ~Scratch_file() { unlink(path.c_str()); }
};
