<template>
  <section class="live-map-page">
    <div class="page-heading">
      <div><div class="eyebrow">MOONRIDE GO · OPERATIONS</div><h1>ცოცხალი რუკა</h1></div>
      <span class="provider">MAPBOX</span>
    </div>
    <div ref="mapCanvas" class="live-map-canvas"></div>
    <p class="map-note">Mapbox რუკა აქტიურია. მძღოლების რეალურ დროში ნიშნულები დაემატება მხოლოდ დადასტურებული GO live-location მონაცემთა წყაროს მიერთების შემდეგ.</p>
  </section>
</template>

<script>
import L from 'leaflet'
import 'leaflet/dist/leaflet.css'

export default {
  name: 'AdminLiveMap',
  data() {
    return {
      map: null,
      accessToken: process.env.VUE_APP_MAPBOX_PUBLIC_TOKEN || ''
    }
  },
  mounted() {
    this.initializeMap()
  },
  beforeDestroy() {
    if (this.map) {
      this.map.remove()
      this.map = null
    }
  },
  methods: {
    initializeMap() {
      if (!this.accessToken.trim()) return
      this.map = L.map(this.$refs.mapCanvas, {
        zoomControl: true,
        attributionControl: true
      }).setView([41.6168, 41.6367], 13)

      L.tileLayer(
        'https://api.mapbox.com/styles/v1/mapbox/dark-v11/tiles/256/{z}/{x}/{y}?access_token=' +
          encodeURIComponent(this.accessToken),
        {
          tileSize: 256,
          maxZoom: 22,
          attribution: '© Mapbox © OpenStreetMap contributors'
        }
      ).addTo(this.map)
    }
  }
}
</script>

<style scoped>
.live-map-page{color:#F2F7FF;padding:20px}
.page-heading{display:flex;align-items:center;justify-content:space-between;margin-bottom:16px}
.eyebrow{font-size:9px;letter-spacing:2px;color:#48B7FF;font-weight:800}
h1{font-size:23px;margin:7px 0 0;font-weight:900}
.provider{font-size:10px;font-weight:900;letter-spacing:1.5px;color:#48B7FF;border:1px solid rgba(72,183,255,.35);border-radius:8px;padding:8px 10px}
.live-map-canvas{width:100%;height:min(70vh,680px);min-height:360px;background:#07152B;border:1px solid rgba(82,145,225,.2);border-radius:14px;overflow:hidden}
.map-note{font-size:11px;line-height:1.6;color:#9DB1D0;margin:12px 2px}
</style>
