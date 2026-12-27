# 商圈、餐饮和生活服务词表

`brands.tsv` 为无表头 UTF-8 文件。每行依次写中文词、逐字带调拼音、分类，用一个制表符分隔。拼音音节之间用一个空格。类别只供汇总和验证，不影响输入时的学习记录。

| 分类 | 范围 |
|---|---|
| mall | 广场、商圈、购物中心、项目名及常用简称 |
| tea、coffee | 茶饮、咖啡店和饮品 |
| hotpot、western、meal | 火锅、西餐、快餐和中餐 |
| bakery、snack | 糕点、零食、小吃和特色餐饮 |
| retail、service、hotel | 超市及便利店、药房、文化娱乐、生活服务和酒店 |

## 选词和维护

本词表用于输入常见名称，保留部分历史称呼、简称和别名。项目更名、闭店、筹建和同名情况均可能存在，不能据此推断门店是否营业或统计营业门店总数。商场条目选择有实际名称依据的项目，不用城市和品牌做笛卡尔积。其余按日常用语独立选词，参照下列公开资料核对名称。未引入招牌图片、广告文案、地址、人员信息、商业地图数据库或第三方输入法词典。

在首次整理时以 pypinyin 0.56 生成读音初稿，再按地名和用词修订。每个字与音节组合必须在仓库 `wanxiang/dicts/zi.dict.yaml` 中存在。同字有多个读音时按词语复核，包括六安、朝阳、台州、重庆、番禺、长沙、都匀、尖沙咀、热干面和理发。部分轻声音节按项目字表使用有调写法。新增条目应保留已有词库的读音和权重，构建阶段增量去重，不依赖联网上述网站。

## 参考资料

- [万达商管的项目介绍](https://www.wandaplazas.com/intro/)与[万达广场项目页](https://www.wandaplazas.com/intro/plaza/)用于核对万达广场、万达茂、万达坊等项目。核对时区分地区导航与广场名称。
- [新城控股商业运营](https://www.seazen.com.cn/business/commercial.html)和[新城控股年度报告](https://www.seazen.com.cn/images/investor/annals2025.pdf)用于核对吾悦的品牌和区域名称。下方列出多地案例便于复查。
- [太古地产项目页](https://www.swireproperties.com/zh-cn/portfolio/current-developments/taikoo-li-qiantan/)、[龙湖商业项目](https://www.longfor.com/detail/220_5d93caf0fc7d96757cf13f0ac7a1a33e.html)、[华润置地报告](https://www.crland.com.hk/societyResponse/2025-04-28/29f503fb-3f43-42d8-8a3a-b53e4d9603bb.pdf)、[中国连锁经营协会购物中心调研](https://www.ccfa.org.cn/portal/cn/xiangxi.jsp?id=446709&ks=%E8%B4%AD%E7%89%A9%E4%B8%AD%E5%BF%83&type=10003)提供其他商业地产参考。
- [中国连锁经营协会餐饮品牌公示](https://www.ccfa.org.cn/portal/cn/xiangxi.jsp?id=446456&ks=%E9%A5%AE&type=10003)、[餐饮专业委员会](https://www.ccfa.org.cn/portal/cn/xiangxic.jsp?type=14&types=6)、[新华网火锅行业报道](https://www.xinhuanet.com/food/20250414/d59a72c177c942ffa88ee80e7f9fefd6/c.html)提供餐饮、火锅和茶饮品牌参考。
- [蜜雪冰城](https://www.mxbc.com/)、[海底捞](https://www.haidilao.com/about/)、[百胜中国](https://www.yumchina.com/companyIntro)介绍各自品牌。
- [便利店调研](https://www.ccfa.org.cn/portal/cn/xiangxi.jsp?id=446527&sharetype=1&type=10003)、[连锁零售调研](https://www.ccfa.org.cn/portal/cn/xiangxi.jsp?id=446620&type=10003)、[华住集团](https://www.hworld.com/group)、[锦江酒店](https://www.jinjianghotels.com/)提供零售和住宿品牌参考。

### 吾悦项目的区域名称核对

每个链接列出资料所涉及的区域，可以据此查找原词或简称。旧公告可能使用当时的项目名称。

- [常州武进、海口](https://www.seazen.com.cn/news/del-274.html)
- [常州天宁、诸暨、渭南](https://www.seazen.com.cn/uploads/20200407092521/f.pdf#page=48)
- [常州星耀城](https://www.seazen.com.cn/news/del-268.html)
- [金坛、嵊州](https://www.seazen.com.cn/uploads/201602059492.pdf#page=21)
- [溧阳、启东、合肥肥东、淮北、淮南、桂林](https://www.seazen.com.cn/uploads/20190318153220/f.pdf#page=33)
- [丹阳、安庆](https://www.seazen.com.cn/uploads/201602059492.pdf#page=46)
- [句容、平湖、南宁](https://www.seazen.com.cn/uploads/20190318155325/f.pdf#page=33)
- [镇江、泰兴、台州玉环、仙居、南昌新建、上饶](https://www.seazen.com.cn/uploads/20190318155325/f.pdf#page=25)
- [苏州高铁、烟台芝罘、保山](https://25.seazen.com.cn/business/commercial.html)
- [苏州吴江、桐乡、南昌](https://www.seazen.com.cn/uploads/20160802102337/f.pdf#page=19)
- [昆山](https://www.seazen.com.cn/about/party-detail-69.html)
- [张家港](https://www.seazen.com.cn/uploads/201602059492.pdf#page=8)
- [南京建邺](https://www.seazen.com.cn/uploads/20220629103135/f.pdf#page=9)
- [连云港海州、慈溪、阜阳、荆州](https://www.seazen.com.cn/uploads/20190318155325/f.pdf#page=21)
- [盐城盐都、大丰、东台、射阳、滨海](https://www.seazen.com.cn/news/del-270.html)
- [高邮、宝应、徐州、唐山、包头、肇庆](https://www.seazen.com.cn/uploads/20190318155325/f.pdf#page=29)
- [宿迁泗阳、西宁城北、黄石大冶](https://www.seazen.com.cn/images/investor/annals2025.pdf#page=126)
- [宿迁宿城、宁波镇海、乌鲁木齐会展、泰安泰山、南阳摩根](https://seazen.com.cn/news/del-301.html)
- [新沂、南浔](https://25.seazen.com.cn/news/del-271.html)
- [上海青浦](https://www.seazen.com.cn/uploads/20170307145332/f.pdf#page=36)
- [青浦](https://seazen.com.cn/news/del-269.html)
- [义乌、瑞安、晋江、长沙松雅湖](https://www.seazen.com.cn/uploads/20170821092708/f.pdf#page=20)
- [温州](https://zjjcmspublic.oss-cn-hangzhou-zwynet-d01-a.internet.cloud.zj.gov.cn/jcms_files/jcms1/web1825/site/attach/0/f90aff203faa49dd811ca66c8444e83b.pdf#page=57)
- [衢州、临沂](https://www.seazen.com.cn/uploads/20170821092708/f.pdf#page=19)
- [宿州](https://seazen.com.cn/news/del-266.html)
- [天津宝坻](https://seazen.com.cn/about/intro.html)
- [天津津南](https://www.seazen.com.cn/uploads/20160802102337/f.pdf#page=16)
- [宁河](https://en.tj.gov.cn/Life/Shopping/202402/t20240220_6540556.html)
- [太原、西安西咸、福州平潭、泰安泰汶、长春北湖、泗州](https://www.seazen.com.cn/business/commercial.html)
- [西安沣西](https://www.seazen.com.cn/uploads/20190318155325/f.pdf#page=32)
- [西安沣东、汉中](https://www.seazen.com.cn/uploads/20190318153220/f.pdf#page=49)
- [青岛即墨、南阳高新](https://www.seazen.com.cn/business/construction.html)
- [淄博周村、商丘睢阳、贵阳经开](https://www.seazen.com.cn/images/investor/annals2025.pdf#page=110)
- [济宁](https://www.jining.gov.cn/art/2021/7/6/art_183_2727092.html)
- [郑州荥阳](https://oss.henan.gov.cn/typtfile/20220222/15b1aa8451574c2ca931d4777edd2695.pdf#page=123)
- [滑县](https://hxrsj.hnhx.gov.cn/hrss/ywzl/jycy/qyzp/webinfo/2025/04/1743086608166967.htm)
- [濮阳](https://www.puyang.gov.cn/content/2026/1475968.html)
- [孝感、襄阳、鄂州、长沙望城、娄底、大足、江津、北碚、永川、中央公园](https://www.seazen.com.cn/news/del-317.html)
- [长沙宁乡](https://ggzy.yueyang.gov.cn/56114/56125/56128/content_2263408.html)
- [常德](https://www.dingcheng.gov.cn/xwdt/dcyw/content_225820)
- [长春绿园、沈阳沈北、中街](https://www.seazen.com.cn/news/del-299.html)
- [重庆大足](https://www.dazu.gov.cn/qzfbm/qwhlyw/lvfw/gou/202411/t20241111_13787936.html)
- [成都龙泉驿、成都武侯、德阳、宜宾、内江、昆明呈贡、昆明安宁、昆明五华、遵义](https://www.seazen.com.cn/news/del-280.html)
- [广安](https://cif.mofcom.gov.cn/newsite/html/sichuan/html/282519/2023/6/12/1686561700350.html)
- [贵阳云岩](https://fgw.guizhou.gov.cn/ztzl/mjtzjpppzl/xmjzbtjxm/202502/P020250624727687359909.pdf#page=1)
- [贵港](https://www.seazen.com.cn/news/del-278.html)
- [钦州](https://www.sport.gov.cn/n20001280/n20001265/n20067706/c30240166/content.html)

## 回归检查清单

1. 检查每行恰有三列，词条不重复，无空读音，音节数与字数一致，各读音在项目单字表中可查。
2. 用拼音全码检查 `wuyue` 可选吾悦，同时保留五月、五岳等原有选词。检查 `wuyueguangchang` 和 `wandaguangchang` 能完整选出广场名。
3. 验证 `luanjinanwandaguangchang`（六安金安万达广场）、`chongqingbeibeiwandaguangchang`（重庆北碚万达广场）和 `changshawangchengwuyueguangchang`（长沙望城吾悦广场）。
4. 分别覆盖茶饮、咖啡、火锅、中餐、西餐、零售、住宿，抽查蜜雪冰城、瑞幸咖啡、巴奴毛肚火锅、西贝莜面村、萨莉亚、胖东来、全季酒店。上游已收录的词也应继续可以选择。
5. 新装和升级都要检查完整部署后的实际候选。隐藏、置顶、降权、学习记录和自定义短语继续优先于系统的显示偏好。
