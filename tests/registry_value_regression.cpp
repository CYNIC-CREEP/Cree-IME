#include <CreeRegistryValue.h>
#include <cassert>
#include <iostream>
int main(){
 std::wstring out;
 const wchar_t path[]=L"C:\\Windows\\System32\\creeime.dll";
 const wchar_t wow[]=L"C:\\Windows\\SysWOW64\\creeime.dll";
 const wchar_t empty[]=L"";
 const wchar_t embedded[]={L'a',0,L'b',0};
 const wchar_t truncated[]={L'a',L'b'};
 assert(CreeReadRegistryPath(path,sizeof(path),sizeof(path),out)&&out==path);
 assert(CreeReadRegistryPath(wow,sizeof(wow),sizeof(wow),out)&&out==wow);
 assert(!CreeReadRegistryPath(path,0,sizeof(path),out)&&out.empty());
 assert(!CreeReadRegistryPath(path,sizeof(path)-1,sizeof(path),out));
 assert(!CreeReadRegistryPath(path,sizeof(path),sizeof(path)-1,out));
 assert(!CreeReadRegistryPath(path,sizeof(path)-sizeof(wchar_t),sizeof(path),out));
 assert(!CreeReadRegistryPath(empty,sizeof(empty),sizeof(empty),out));
 assert(!CreeReadRegistryPath(embedded,sizeof(embedded),sizeof(embedded),out));
 assert(!CreeReadRegistryPath(truncated,sizeof(truncated),sizeof(truncated),out));
 assert(!CreeReadRegistryPath(nullptr,sizeof(path),sizeof(path),out));
 std::cout<<"PASS: 10 registry path buffer assertions\n";
}
