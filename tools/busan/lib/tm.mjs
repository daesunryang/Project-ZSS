// Transverse Mercator (Krueger series, 4th order in n) for the V-World building shapes.
// Parameters come from the .prj text of the shapefile (parsePrj), never from an assumption.
// Plain node, no dependencies. Accuracy: well under a millimetre within a few degrees of the central meridian.

// Reads the numbers of an ESRI/OGC WKT PROJCS text. Throws when it is not a Transverse Mercator in metres.
export function parsePrj(text) {
  const num = name => {
    const m = new RegExp(`PARAMETER\\["${name}",\\s*([-0-9.eE+]+)\\]`, 'i').exec(text);
    if (!m) throw new Error('prj: no PARAMETER ' + name);
    return Number(m[1]);
  };
  if (!/PROJECTION\["Transverse_Mercator"\]/i.test(text)) throw new Error('prj: not a Transverse_Mercator projection');
  const sph = /SPHEROID\["([^"]*)",\s*([-0-9.eE+]+),\s*([-0-9.eE+]+)/i.exec(text);
  if (!sph) throw new Error('prj: no SPHEROID');
  const unit = /UNIT\["m(?:et(?:er|re))?",\s*1(?:\.0*)?\]/i.test(text);
  if (!unit) throw new Error('prj: the linear unit is not the metre');
  const datum = /DATUM\["([^"]*)"/i.exec(text);
  const auth = [...text.matchAll(/AUTHORITY\["EPSG",\s*"?(\d+)"?\]/gi)].pop();
  return {
    a: Number(sph[2]), invf: Number(sph[3]), spheroid: sph[1], datum: datum ? datum[1] : '',
    lon0: num('central_meridian'), lat0: num('latitude_of_origin'), k0: num('scale_factor'),
    fe: num('false_easting'), fn: num('false_northing'), epsg: auth ? Number(auth[1]) : 0,
  };
}

export function makeTm(p) {
  const f = 1 / p.invf, n = f / (2 - f), n2 = n * n, n3 = n2 * n, n4 = n3 * n;
  const e = 2 * Math.sqrt(n) / (1 + n);
  const A = p.a / (1 + n) * (1 + n2 / 4 + n4 / 64);
  const al = [n / 2 - 2 * n2 / 3 + 5 * n3 / 16 + 41 * n4 / 180, 13 * n2 / 48 - 3 * n3 / 5 + 557 * n4 / 1440, 61 * n3 / 240 - 103 * n4 / 140, 49561 * n4 / 161280];
  const be = [n / 2 - 2 * n2 / 3 + 37 * n3 / 96 - n4 / 360, n2 / 48 + n3 / 15 - 437 * n4 / 1440, 17 * n3 / 480 - 37 * n4 / 840, 4397 * n4 / 161280];
  const de = [2 * n - 2 * n2 / 3 - 2 * n3 + 116 * n4 / 45, 7 * n2 / 3 - 8 * n3 / 5 - 227 * n4 / 45, 56 * n3 / 15 - 136 * n4 / 35, 4279 * n4 / 630];
  const rad = Math.PI / 180;
  const conformalTan = phi => { const s = Math.sin(phi); return Math.sinh(Math.atanh(s) - e * Math.atanh(e * s)); };
  const xi0p = Math.atan(conformalTan(p.lat0 * rad));
  let xi0 = xi0p;
  for (let j = 0; j < 4; j++) xi0 += al[j] * Math.sin(2 * (j + 1) * xi0p);
  return {
    // lon, lat in degrees -> [easting, northing] in metres
    forward(lon, lat) {
      const t = conformalTan(lat * rad), dl = (lon - p.lon0) * rad;
      const xip = Math.atan2(t, Math.cos(dl)), etap = Math.atanh(Math.sin(dl) / Math.sqrt(1 + t * t));
      let xi = xip, eta = etap;
      for (let j = 0; j < 4; j++) { const k = 2 * (j + 1); xi += al[j] * Math.sin(k * xip) * Math.cosh(k * etap); eta += al[j] * Math.cos(k * xip) * Math.sinh(k * etap); }
      return [p.fe + p.k0 * A * eta, p.fn + p.k0 * A * (xi - xi0)];
    },
    // easting, northing in metres -> [lon, lat] in degrees
    inverse(x, y) {
      const xi = (y - p.fn) / (p.k0 * A) + xi0, eta = (x - p.fe) / (p.k0 * A);
      let xip = xi, etap = eta;
      for (let j = 0; j < 4; j++) { const k = 2 * (j + 1); xip -= be[j] * Math.sin(k * xi) * Math.cosh(k * eta); etap -= be[j] * Math.cos(k * xi) * Math.sinh(k * eta); }
      const chi = Math.asin(Math.sin(xip) / Math.cosh(etap));
      let phi = chi;
      for (let j = 0; j < 4; j++) phi += de[j] * Math.sin(2 * (j + 1) * chi);
      return [p.lon0 + Math.atan2(Math.sinh(etap), Math.cos(xip)) / rad, phi / rad];
    },
  };
}
