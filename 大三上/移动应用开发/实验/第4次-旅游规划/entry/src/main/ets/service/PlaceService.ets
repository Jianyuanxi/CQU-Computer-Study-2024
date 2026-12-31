/**
 * 地点服务（Map Kit site）：点击地图后反查地名、按关键词搜索景点。
 */
import { mapCommon, site } from '@kit.MapKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

/** 搜索结果中的一项 */
export class PlaceItem {
  name: string = '';
  address: string = '';
  lat: number = 0;
  lng: number = 0;
}

/** 景点详情（携程式详情页用）；字段取不到时为空 */
export class PlaceDetail {
  rating: number = 0;
  category: string = '';
  openText: string = '';
  phone: string = '';
  address: string = '';
  intro: string = '';
}

export class PlaceService {
  /** 按名称在坐标附近搜同名地点，取最近一条的 POI 详情（评分、营业时间、电话、简介） */
  static async detail(name: string, lat: number, lng: number): Promise<PlaceDetail> {
    const d: PlaceDetail = new PlaceDetail();
    try {
      const r: site.SearchByTextResult = await site.searchByText({
        query: name, language: 'zh', pageSize: 5, location: { latitude: lat, longitude: lng }, radius: 2000
      });
      const sites: site.Site[] = r.sites ?? [];
      if (sites.length === 0) {
        return d;
      }
      const s: site.Site = sites[0];
      d.address = s.formatAddress ?? '';
      const poi: site.Poi | undefined = s.poi;
      if (poi !== undefined) {
        d.rating = poi.rating ?? 0;
        d.phone = poi.phone ?? '';
        d.category = poi.poiTypes !== undefined && poi.poiTypes.length > 0 ? PlaceService.typeName(poi.poiTypes[0]) : '';
        const texts: string[] = poi.openingHours?.texts ?? [];
        d.openText = texts.length > 0 ? texts[0] : '';
        d.intro = poi.description ?? poi.abstractText ?? '';
      }
    } catch (e) {
      hilog.warn(0x0000, 'Place', 'detail failed: %{public}s', JSON.stringify(e));
    }
    return d;
  }

  /** POI 类型码 → 中文；认不出的英文码返回空串（界面不显示） */
  static typeName(code: string): string {
    const c: string = code.toUpperCase();
    const pairs: string[][] = [
      ['TOURIST', '景点'], ['SCENIC', '景点'], ['PARK', '公园'], ['MUSEUM', '博物馆'], ['TEMPLE', '寺庙'],
      ['RESTAURANT', '餐饮'], ['FOOD', '餐饮'], ['CAFE', '咖啡'], ['HOTEL', '酒店'], ['SHOPPING', '购物'],
      ['MALL', '商场'], ['STATION', '车站'], ['SUBWAY', '地铁'], ['GOVERNMENT', '政府机构'], ['SCHOOL', '学校'],
      ['UNIVERSITY', '高校'], ['HOSPITAL', '医院'], ['BANK', '银行'], ['ADDRESS', '地址'], ['STREET', '街道']
    ];
    for (const p of pairs) {
      if (c.includes(p[0])) {
        return p[1];
      }
    }
    return /^[A-Z_]+$/.test(c) ? '' : code;
  }

  /** 坐标 → 地名：优先最近的 POI，其次结构化地址，失败返回坐标文字 */
  static async nameOf(p: mapCommon.LatLng): Promise<string> {
    try {
      const r: site.ReverseGeocodeResult = await site.reverseGeocode({ location: p, language: 'zh', radius: 200 });
      const poi: string | undefined = r.pois !== undefined && r.pois.length > 0 ? r.pois[0].name : undefined;
      if (poi !== undefined && poi.length > 0) {
        return poi;
      }
      if (r.addressDescription !== undefined && r.addressDescription.length > 0) {
        return PlaceService.shortAddress(r.addressDescription);
      }
    } catch (e) {
      hilog.warn(0x0000, 'Place', 'reverseGeocode failed: %{public}s', JSON.stringify(e));
    }
    return `位置 ${p.latitude.toFixed(4)}, ${p.longitude.toFixed(4)}`;
  }

  /** 去掉「省/市/区县」前缀，只留街道和门牌，如「湖北省武汉市江岸区四唯街道」→「四唯街道」 */
  static shortAddress(addr: string): string {
    const m: RegExpMatchArray | null = addr.match(/^(.+?(省|自治区))?(.+?(市|自治州|地区|盟))?(.+?(区|县|旗))?(.+)$/);
    const rest: string = m !== null && m[7] !== undefined ? m[7] : addr;
    return rest.length >= 2 ? rest : addr;
  }

  /** 关键词搜索（以 near 为中心，50 km 内） */
  static async search(query: string, near: mapCommon.LatLng | undefined): Promise<PlaceItem[]> {
    const params: site.SearchByTextParams = { query: query, language: 'zh', pageSize: 20 };
    if (near !== undefined) {
      params.location = near;
      params.radius = 50000;
    }
    const r: site.SearchByTextResult = await site.searchByText(params);
    const out: PlaceItem[] = [];
    for (const s of r.sites ?? []) {
      if (s.location === undefined) {
        continue;
      }
      const it: PlaceItem = new PlaceItem();
      it.name = s.name ?? '未命名地点';
      it.address = s.formatAddress ?? '';
      it.lat = s.location.latitude;
      it.lng = s.location.longitude;
      out.push(it);
    }
    return out;
  }
}
