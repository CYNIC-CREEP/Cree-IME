#pragma once

#define WEASEL_CODE_NAME "CreeIME"
#define WEASEL_REG_KEY L"Software\\CreeIME\\InputMethod"
#define RIME_REG_KEY L"Software\\CreeIME"

#define STRINGIZE(x) #x
#define VERSION_STR(x) STRINGIZE(x)
#define WEASEL_VERSION VERSION_STR(VERSION_MAJOR.VERSION_MINOR.VERSION_PATCH)
