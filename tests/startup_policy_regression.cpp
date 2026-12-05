#include <CreeStartupPolicy.h>
#include <cassert>
#include <iostream>
int main(){
 assert(CreeReadyStatus(L"action=status\nstatus.disabled=0\nstatus.schema_id=wanxiang\nstatus.ascii_mode=0\n.\n"));
 assert(CreeReadyStatus(L"status.disabled=0\r\nstatus.schema_id=wanxiang_english\r\nstatus.ascii_mode=1\r\n"));
 assert(!CreeReadyStatus(L""));
 assert(!CreeReadyStatus(L"status.disabled=1\nstatus.schema_id=wanxiang\nstatus.ascii_mode=0\n"));
 assert(!CreeReadyStatus(L"status.disabled=0\nstatus.schema_id=.default\nstatus.ascii_mode=0\n"));
 assert(!CreeReadyStatus(L"status.disabled=0\nstatus.schema_id=wanxiang\n"));
 assert(!CreeReadyStatus(L"status.disabled=0\nstatus.schema_id=other\nstatus.ascii_mode=0\n"));
 assert(!CreeReadyStatus(L"comment=status.disabled=0\nstatus.schema_id=wanxiang\nstatus.ascii_mode=0\n"));
 assert(!CreeReadyStatus(L"status.disabled=0\nstatus.schema_id=wanxiang\nstatus.ascii_mode=10\n"));
 std::cout<<"PASS: 9 startup status assertions\n";
}
