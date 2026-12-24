#ifndef CREE_LOGGGING_H_
#define CREE_LOGGGING_H_

#ifdef CREE_ENABLE_LOGGING
#define GLOG_NO_ABBREVIATED_SEVERITIES
#pragma warning(disable : 4244)
#include <glog/logging.h>
#pragma warning(default : 4244)
#else
#include "no_logging.h"
#endif  // CREE_ENABLE_LOGGING

#endif  // CREE_LOGGGING_H_
