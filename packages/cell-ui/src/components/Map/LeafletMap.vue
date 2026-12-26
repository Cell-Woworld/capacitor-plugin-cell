<template>
  <div style="position: relative; width: 100%; height: 100%;">
    <div :style="elem.style || 'width: 100%; height: 100%; min-height: 300px;'" :id="mapId" ref="map"></div>
    <div style="position: absolute; top: 50%; left: 50%; z-index: 9999; pointer-events: none; transform: translate(-50%, -100%);">
      <div style="width: 24px; height: 24px; background: #1976D2; border: 3px solid white; border-radius: 50%; box-shadow: 0 2px 8px rgba(0,0,0,0.3); margin: 0 auto 0;"></div>
      <div style="width: 0; height: 0; border-left: 10px solid transparent; border-right: 10px solid transparent; border-top: 14px solid #1976D2; margin: -1px auto 0;"></div>
    </div>
  </div>
</template>

<script>
import { isInChinaMainland, wgs84ToGcj02, gcj02ToWgs84, getTileLayerConfig } from '@/utils/chinaMapCoord';

export default {
  name: 'LeafletMap',
  props: {
    elem: {
      type: Object,
      default: () => ({})
    },
    center: {
      type: Object,
      default: () => ({ lat: 25.033606, lng: 121.565150 })
    },
    zoom: {
      type: Number,
      default: 14
    },
    locations: {
      type: Array,
      default: () => []
    }
  },
  data() {
    return {
      mapInstance: null,
      resizeObserver: null,
      markerInstances: [],
      polylineInstance: null,
      mapId: 'leaflet-map-' + Math.random().toString(36).substr(2, 9),
      centerMoveEndTimeout: null,
      appliedCenterSig: null,
      lastFittedMarkersSig: null,
      tileLayerInstance: null,
      currentRegionKey: null
    };
  },
  watch: {
    center: {
      handler() {
        this.resetCenter();
      },
      deep: true
    },
    locations: {
      handler() {
        this.setMarkers();
      },
      deep: true
    },
    'elem.map': {
      handler() {
        this.logZoomTrace('watch:elem.map', {
          markersCount: ((this.elem.map && this.elem.map.markers) || []).length,
          hasCenter: !!(this.elem.map && this.elem.map.center),
          hasPolyline: !!(this.elem.map && this.elem.map.polyline && this.elem.map.polyline.points && this.elem.map.polyline.points.length)
        });
        this.setCustomMarkers();
        this.drawPolyline();
        this.updateClickHandler();
        this.updateCenter();
        this.updateZoom();
      },
      deep: true
    }
  },
  mounted() {
    this.loadLeaflet().then(() => {
      this.initMap();
      this.observeResize();
    });
  },
  beforeUnmount() {
    if (this.resizeObserver) {
      this.resizeObserver.disconnect();
      this.resizeObserver = null;
    }
    if (this.mapInstance) {
      this.mapInstance.remove();
      this.mapInstance = null;
    }
    this.tileLayerInstance = null;
    this.currentRegionKey = null;
  },
  methods: {
    handleClick: function (item) {
      if (window.WsClient.proto_root_ === undefined) {
        window.console.log("protobuf is not ready");
        return;
      }
      const { id, value } = item;
      var _ui_event = { id: id, content: JSON.stringify(value) };
      window.WsClient.PacketOut("Generic.Client.Clicked", _ui_event);
    },
    logZoomTrace(event, payload = {}) {
      try {
        const zoom = this.mapInstance && typeof this.mapInstance.getZoom === 'function' ? this.mapInstance.getZoom() : null;
        const center = this.mapInstance && typeof this.mapInstance.getCenter === 'function' ? this.mapInstance.getCenter() : null;
        const centerObj = center ? { lat: Number(center.lat.toFixed ? center.lat.toFixed(6) : center.lat), lng: Number(center.lng.toFixed ? center.lng.toFixed(6) : center.lng) } : null;
        console.log('[LeafletMap][zoom-trace]', event, Object.assign({ zoom, center: centerObj, mapId: this.mapId }, payload));
      } catch (e) {
        console.log('[LeafletMap][zoom-trace]', event, { error: String(e), mapId: this.mapId });
      }
    },
    loadLeaflet() {
      return new Promise((resolve, reject) => {
        if (window.L) {
          resolve();
          return;
        }
        
        const link = document.createElement('link');
        link.rel = 'stylesheet';
        link.href = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.css';
        document.head.appendChild(link);
        
        const script = document.createElement('script');
        script.src = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.js';
        script.onload = () => resolve();
        script.onerror = () => reject(new Error('Failed to load Leaflet script'));
        document.head.appendChild(script);
      });
    },
    // Converts a WGS-84 coordinate to the currently displayed datum
    // (GCJ-02 on mainland tiles, WGS-84 elsewhere).
    toDisplayLatLng(lat, lng) {
      const inCN = this.currentRegionKey === null ? isInChinaMainland(lat, lng) : this.currentRegionKey === 'CN';
      if (!inCN) return [lat, lng];
      const p = wgs84ToGcj02(lat, lng);
      return [p.lat, p.lng];
    },
    // Converts a displayed (GCJ-02) coordinate back to WGS-84.
    fromDisplayLatLng(lat, lng) {
      if (this.currentRegionKey !== 'CN') return { lat, lng };
      return gcj02ToWgs84(lat, lng);
    },
    // Switches the tile layer when the WGS-84 position crosses the region
    // boundary; returns true when a new layer was mounted.
    syncTileLayer(wgsLat, wgsLng) {
      if (!window.L || !this.mapInstance) return false;
      const cfg = getTileLayerConfig(wgsLat, wgsLng);
      if (this.tileLayerInstance && this.currentRegionKey === cfg.regionKey) return false;
      if (this.tileLayerInstance) {
        this.mapInstance.removeLayer(this.tileLayerInstance);
        this.tileLayerInstance = null;
      }
      const L = window.L;
      this.tileLayerInstance = L.tileLayer(cfg.url, {
        subdomains: cfg.subdomains,
        attribution: cfg.attribution,
        tileSize: 256
      }).addTo(this.mapInstance);
      this.currentRegionKey = cfg.regionKey;
      return true;
    },
    initMap() {
      if (!window.L || !this.$refs.map) return;
      
      const L = window.L;
      const c = this.getDynamicCenter() || this.center;
      const z = this.getEffectiveZoom();
      const cfg = getTileLayerConfig(c.lat, c.lng);
      this.currentRegionKey = cfg.regionKey;
      this.mapInstance = L.map(this.$refs.map).setView(this.toDisplayLatLng(c.lat, c.lng), z);
      this.appliedCenterSig = this.centerSig(this.getDynamicCenter());
      this.logZoomTrace('initMap:after-setView', { initialCenter: c, propZoom: this.zoom, effectiveZoom: z, dynamicCenter: this.getDynamicCenter() });

      this.syncTileLayer(c.lat, c.lng);
      
      this.mapInstance.on('zoomstart', () => this.logZoomTrace('event:zoomstart'));
      this.mapInstance.on('zoomend', () => this.logZoomTrace('event:zoomend'));
      this.mapInstance.on('moveend', () => this.logZoomTrace('event:moveend'));

      this.updateClickHandler();
      this.setMarkers();
      this.setCustomMarkers();
      this.drawPolyline();
      this.logZoomTrace('initMap:done', {
        markersCount: ((this.elem.map && this.elem.map.markers) || []).length,
        hasPolyline: !!(this.elem.map && this.elem.map.polyline && this.elem.map.polyline.points && this.elem.map.polyline.points.length)
      });
    },
    updateClickHandler() {
      if (!this.mapInstance) return;
      this.mapInstance.off('moveend', this.onMoveEnd);
      this.mapInstance.on('moveend', this.onMoveEnd);
    },
    onMoveEnd() {
      if (this.centerMoveEndTimeout) {
        clearTimeout(this.centerMoveEndTimeout);
      }
      this.centerMoveEndTimeout = setTimeout(() => {
        if (!this.mapInstance) return;
        const center = this.mapInstance.getCenter();
        const wgs = this.fromDisplayLatLng(center.lat, center.lng);
        const lat = wgs.lat.toFixed(6);
        const lng = wgs.lng.toFixed(6);
        this.appliedCenterSig = this.centerSig({ lat: parseFloat(lat), lng: parseFloat(lng) });
        this.logZoomTrace('onMoveEnd:emit-app_map_center', { emittedCenter: { lat: parseFloat(lat), lng: parseFloat(lng) } });
        this.handleClick({
          id: 'app_map_center',
          value: { lat: parseFloat(lat), lng: parseFloat(lng), address: `${lat}, ${lng}` }
        });
      }, 300);
    },
    observeResize() {
      // The map may be initialized while its container is hidden (0x0), e.g. the
      // shell map under the login screen. Leaflet caches that size, so re-measure
      // whenever the container gets real dimensions again.
      if (typeof ResizeObserver === 'undefined' || !this.$refs.map) return;
      this.resizeObserver = new ResizeObserver(() => {
        if (!this.mapInstance || !this.$refs.map) return;
        const rect = this.$refs.map.getBoundingClientRect();
        if (rect.width > 0 && rect.height > 0) {
          this.mapInstance.invalidateSize({ pan: false });
        }
      });
      this.resizeObserver.observe(this.$refs.map);
    },
    updateCenter() {
      if (!this.mapInstance) return;
      const c = this.getDynamicCenter();
      if (!c) return;
      this.mapInstance.invalidateSize({ pan: false });
      const sig = this.centerSig(c);
      if (sig === null || sig === this.appliedCenterSig) {
        this.logZoomTrace('updateCenter:skip', { reason: sig === null ? 'no-sig' : 'same-sig', sig, appliedCenterSig: this.appliedCenterSig, targetCenter: c });
        return;
      }
      this.appliedCenterSig = sig;
      this.logZoomTrace('updateCenter:panTo:before', { targetCenter: c, sig });
      const switched = this.syncTileLayer(c.lat, c.lng);
      this.mapInstance.panTo(this.toDisplayLatLng(c.lat, c.lng));
      this.logZoomTrace('updateCenter:panTo:after', { targetCenter: c, sig });
      if (switched) {
        this.setMarkers();
        this.setCustomMarkers();
        this.drawPolyline();
      }
    },
    getDynamicCenter() {
      const m = (this.elem && this.elem.map) || {};
      if (m.center && m.center.lat && m.center.lng) {
        return { lat: Number(m.center.lat), lng: Number(m.center.lng) };
      }
      return null;
    },
    centerSig(c) {
      if (!c || c.lat == null || c.lng == null) return null;
      return Number(c.lat) + ',' + Number(c.lng);
    },
    getEffectiveZoom() {
      const mz = this.elem && this.elem.map && this.elem.map.zoom;
      const n = Number(mz);
      if (mz !== undefined && mz !== null && mz !== '' && !isNaN(n) && n > 0) return n;
      return this.zoom;
    },
    updateZoom() {
      if (!this.mapInstance) return;
      const mz = this.elem && this.elem.map && this.elem.map.zoom;
      const n = Number(mz);
      if (mz === undefined || mz === null || mz === '' || isNaN(n) || n <= 0) return;
      const current = typeof this.mapInstance.getZoom === 'function' ? this.mapInstance.getZoom() : null;
      if (current === n) return;
      this.logZoomTrace('updateZoom:setZoom', { from: current, to: n, source: 'elem.map.zoom' });
      this.mapInstance.setZoom(n);
    },
    resetCenter() {
      const c = this.getDynamicCenter() || this.center;
      if (this.mapInstance && c && c.lat && c.lng) {
        const sig = this.centerSig(c);
        const z = this.getEffectiveZoom();
        if (sig === this.appliedCenterSig) {
          this.logZoomTrace('resetCenter:skip', { reason: 'same-sig', sig, targetCenter: c, propZoom: this.zoom, effectiveZoom: z });
          return;
        }
        this.appliedCenterSig = sig;
        this.logZoomTrace('resetCenter:setView:before', { targetCenter: c, propZoom: this.zoom, effectiveZoom: z, sig });
        const switched = this.syncTileLayer(c.lat, c.lng);
        this.mapInstance.setView(this.toDisplayLatLng(c.lat, c.lng), z);
        this.logZoomTrace('resetCenter:setView:after', { targetCenter: c, propZoom: this.zoom, effectiveZoom: z, sig });
        if (switched) {
          this.setMarkers();
          this.setCustomMarkers();
          this.drawPolyline();
        }
      }
    },
    clearMarkers() {
      if (!window.L || !this.mapInstance) return;
      this.markerInstances.forEach(marker => {
        this.mapInstance.removeLayer(marker);
      });
      this.markerInstances = [];
    },
    setMarkers() {
      if (!window.L || !this.mapInstance) return;
      
      this.clearMarkers();
      
      const L = window.L;
      this.locations.forEach(location => {
        const marker = L.marker(this.toDisplayLatLng(location.lat, location.lng)).addTo(this.mapInstance);
        if (location.name) {
          marker.bindPopup(`<b>${location.name}</b>`);
        }
        this.markerInstances.push(marker);
        
        marker.on('click', () => {
          marker.openPopup();
          if (this.elem && this.elem.id) {
            this.handleClick({
              id: this.elem.id,
              value: location
            });
          }
        });
      });
    },
    setCustomMarkers() {
      if (!window.L || !this.mapInstance) return;
      
      this.clearMarkers();
      
      const markers = (this.elem.map && this.elem.map.markers) || [];
      const L = window.L;
      const markerSummary = markers.map(m => ({ lat: m.lat, lng: m.lng, label: m.label, type: m.type }));
      const markersSig = JSON.stringify(markers.map(m => [m.lat, m.lng, m.label || '', m.type || '']));
      const mapCfg = (this.elem && this.elem.map) || {};
      const noAutoFitBounds = mapCfg.no_auto_fit_bounds === true || mapCfg.no_auto_fit_bounds === 'true';
      const autoFitBounds = !noAutoFitBounds;
      this.logZoomTrace('setCustomMarkers:start', { markersCount: markers.length, markers: markerSummary, autoFitBounds, no_auto_fit_bounds: mapCfg.no_auto_fit_bounds, markersSig, lastFittedMarkersSig: this.lastFittedMarkersSig });
      markers.forEach(m => {
        let icon = new L.Icon.Default();
        
        const markerTypeEnum = (window.WsClient && window.WsClient.proto_root_) ? window.WsClient.proto_root_.lookupEnum('MarkerType') : null;
        const emojiType = markerTypeEnum && markerTypeEnum.values ? markerTypeEnum.values.EMOJI : 17;
        const mdiType = markerTypeEnum && markerTypeEnum.values ? markerTypeEnum.values.MDI : 18;
        const normalizedType = typeof m.type === 'string'
          ? (isNaN(Number(m.type)) ? (markerTypeEnum && markerTypeEnum.values && markerTypeEnum.values[m.type]) : Number(m.type))
          : m.type;

        switch (normalizedType) {
          case emojiType: {
            icon = L.divIcon({
              html: '<div style="font-size: 24px; filter: drop-shadow(0 2px 4px rgba(0,0,0,0.5));">' + m.content + '</div>',
              className: 'leaflet-custom-marker',
              iconSize: [30, 30],
              iconAnchor: [15, 25]
            });
            break;
          }
          case mdiType: {
            const rawContent = m.content || 'map-marker';
            const iconClass = rawContent.startsWith('mdi-') ? `mdi ${rawContent}` : (rawContent.startsWith('mdi ') ? rawContent : `mdi mdi-${rawContent}`);
            const iconColor = m.color ? `color: ${m.color};` : '';
            icon = L.divIcon({
              html: `<div style="font-size: 28px; line-height: 1; filter: drop-shadow(0 2px 4px rgba(0,0,0,0.5)); ${iconColor}"><i class="${iconClass}"></i></div>`,
              className: 'leaflet-custom-marker',
              iconSize: [30, 30],
              iconAnchor: [15, 25]
            });
            break;
          }
        }
        
        const marker = L.marker(this.toDisplayLatLng(m.lat, m.lng), { icon }).addTo(this.mapInstance);
        if (m.label) {
          marker.bindTooltip(m.label, { permanent: false, direction: 'top' });
        }
        this.markerInstances.push(marker);
      });
      
      if (markers.length >= 2) {
        if (!autoFitBounds) {
          this.logZoomTrace('setCustomMarkers:skip-fitBounds:autoFitBounds-false', { markersCount: markers.length, markersSig });
        } else if (markersSig === this.lastFittedMarkersSig) {
          this.logZoomTrace('setCustomMarkers:skip-fitBounds:same-markers', { markersCount: markers.length, markersSig });
        } else {
          const group = L.featureGroup(this.markerInstances);
          const bounds = group.getBounds();
          const paddedBounds = bounds.pad(0.3);
          const sw = bounds.getSouthWest();
          const ne = bounds.getNorthEast();
          this.logZoomTrace('setCustomMarkers:fitBounds:before', {
            markersCount: markers.length,
            markersSig,
            bounds: { sw: { lat: sw.lat, lng: sw.lng }, ne: { lat: ne.lat, lng: ne.lng } },
            paddedBounds: { sw: { lat: paddedBounds.getSouthWest().lat, lng: paddedBounds.getSouthWest().lng }, ne: { lat: paddedBounds.getNorthEast().lat, lng: paddedBounds.getNorthEast().lng } }
          });
          this.mapInstance.fitBounds(paddedBounds);
          this.lastFittedMarkersSig = markersSig;
          this.logZoomTrace('setCustomMarkers:fitBounds:after', { markersCount: markers.length, markersSig });
        }
      } else {
        this.lastFittedMarkersSig = null;
        this.logZoomTrace('setCustomMarkers:no-fitBounds', { markersCount: markers.length, markersSig });
      }
    },
    drawPolyline() {
      if (!window.L || !this.mapInstance) return;
      
      if (this.polylineInstance) {
        this.mapInstance.removeLayer(this.polylineInstance);
        this.polylineInstance = null;
      }
      
      const polylineData = (this.elem.map && this.elem.map.polyline) || {};
      const points = polylineData.points || [];
      if (points.length >= 2) {
        const L = window.L;
        const latlngs = points.map(p => this.toDisplayLatLng(p.lat, p.lng));
        
        this.polylineInstance = L.polyline(latlngs, {
          color: polylineData.color || '#3b82f6',
          weight: polylineData.width || 3,
          dashArray: '5, 10',
          opacity: 0.7
        }).addTo(this.mapInstance);
      }
    }
  }
};
</script>
