#include <CreeStartupPolicy.h>
#include <cassert>
#include <iostream>
int main(){
 for(const auto* flag:{L"/ready",L"/quit",L"/ensure",L"/autostart",L"/q"}){
   assert(CreeServiceCommand((std::wstring(L" \t")+flag+L" \r\n").c_str())==flag);
   assert(CreeServiceCommand(flag)==flag);
 }
 assert(CreeServiceCommand(nullptr).empty() && CreeServiceCommand(L"  ").empty());
 assert(CreeServiceCommand(L"/ready x ")!=L"/ready");
 assert(CreeServiceCommand(L"/query-candidates key \"folder name\"  ")==L"/query-candidates key \"folder name\"");
 std::cout<<"PASS: raw Windows service commands and preserved internal spaces\n";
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
