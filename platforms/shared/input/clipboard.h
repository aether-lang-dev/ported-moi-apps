#pragma once

int moi_put_html(const char *plain, const char *html);
char *moi_read_html(void);
// SDL selection backend for Linux and the Windows dummy driver.
int moi_selection_write(const char *plain, const char *html);
char *moi_selection_read(void);

void moi_clipboard_register(void);
void moi_clipboard_close(void);
