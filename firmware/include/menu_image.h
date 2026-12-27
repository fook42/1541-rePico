/**********************************
 * header - generate menu image header
 *
 * Author: F00K42
 * Last change: 2026/09/23
 ***********************************/

#ifndef _MENU_IMAGE_H
#define _MENU_IMAGE_H

#include <stdint.h>
#include "hw_config.h"
#include "f_util.h"
#include "ff.h"

enum {
    TYPE_NONE = 0,
    TYPE_DIR = 1,
    TYPE_D64 = 2,
    TYPE_G64 = 3,
    TYPE_PRG = 4,
    TYPE_TXT = 5,
    TYPE_VALID = 255,
    TYPE_UNKNOWN = 255
};

#define CBMDOS_TYPE_PRG         (0x82)

// offset inside directory track of ID1+ID2
#define DIR_ID_OFFSET           (0xA2)

#define DIR_SECTOR_INTERLEAVE   (3)

#define DIR_ENTRY_LENGTH        (0x20)
#define DIR_ENTRYFIELD_FILETYPE (2)
#define DIR_ENTRYFIELD_TRACK    (3)
#define DIR_ENTRYFIELD_SECTOR   (4)
#define DIR_ENTRYFIELD_FILENAME (5)
#define DIR_ENTRYFIELD_SIZE_L   (30)
#define DIR_ENTRYFIELD_SIZE_H   (31)

typedef struct {
    enum {
        MENU_CONTENT_NONE = 0,
        MENU_CONTENT_DIR,
        MENU_CONTENT_FILE
    } content_type;
    DIR* dir_obj;
    FIL* file_obj;
    FILINFO* file_info;
} menu_content_t;

void generate_empty_image(const uint8_t image_id1, const uint8_t image_id2, const uint8_t track_number);
void generate_bam(const char* const image_name, const uint8_t* const image_id_buffer);

void generate_directory_entry(const char* filename, const uint8_t filetype, const uint8_t des_track, const uint8_t des_sector, const uint16_t size);
size_t generate_menu_file(DIR* dir_obj, const uint8_t* dir_path, const uint8_t dest_track, const uint8_t max_blocks);
void create_menu_image(const char* menu_path, menu_content_t* menu_obj, uint8_t* id1_p, uint8_t* id2_p, uint8_t* num_tracks_p, char* image_name_p, const uint8_t datafile_limit);

size_t generate_textmenu_file(FIL* file_obj, FILINFO* file_info, const uint8_t* dir_path, const uint8_t dest_track, const uint8_t max_blocks);

#endif