<template>
  <section class="map-card">
    <div class="map-heading">
      <div><strong>რუკა</strong><small>Mapbox · Batumi</small></div>
      <button type="button" :disabled="locating || !mapReady" @click="locate">
        {{ locating ? 'იტვირთება…' : 'ჩემი მდებარეობა' }}
      </button>
    </div>
    <div ref="mapCanvas" class="map-canvas"></div>
    <p v-if="status" class="map-status" role="status">{{ status }}</p>
  </section>
</template>

<script>
import maplibregl from 'maplibre-gl'
import { Geolocation } from '@capacitor/geolocation'

export default {
  name: 'MapboxDriverMap',
  data() {
    return {
      map: null,
      marker: null,
      mapReady: false,
      locating: false,
      status: '',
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
      if (!this.accessToken.trim()) {
        this.status = 'Mapbox-ის გასააქტიურებლად საჭიროა MAPBOX_PUBLIC_TOKEN.'
        return
      }
      const tileUrl = 'https://api.mapbox.com/styles/v1/mapbox/dark-v11/tiles/256/{z}/{x}/{y}?access_token=' +
        encodeURIComponent(this.accessToken)
      this.map = new maplibregl.Map({
        container: this.$refs.mapCanvas,
        style: {
          version: 8,
          sources: {
            moonrideMapboxRaster: {
              type: 'raster',
              tiles: [tileUrl],
              tileSize: 256,
              attribution: '© Mapbox © OpenStreetMap contributors'
            }
          },
          layers: [
            {
              id: 'moonride-mapbox-raster',
              type: 'raster',
              source: 'moonrideMapboxRaster',
              minzoom: 0,
              maxzoom: 22
            }
          ]
        },
        center: [41.6367, 41.6168],
        zoom: 12,
        attributionControl: true
      })
      this.map.addControl(new maplibregl.NavigationControl(), 'top-right')
      this.map.once('load', () => {
        this.mapReady = true
        this.status = 'Mapbox რუკა მზად არის.'
      })
      this.map.on('error', () => {
        if (!this.mapReady) this.status = 'Mapbox რუკის ჩატვირთვა ვერ მოხერხდა. შეამოწმე წვდომა და ინტერნეტი.'
      })
    },
    async locate() {
      if (!this.map || !this.mapReady || this.locating) return
      this.locating = true
      this.status = ''
      try {
        let permission = await Geolocation.checkPermissions()
        if (permission.location !== 'granted' && permission.coarseLocation !== 'granted') {
          permission = await Geolocation.requestPermissions()
        }
        if (permission.location !== 'granted' && permission.coarseLocation !== 'granted') {
          throw new Error('მდებარეობის ნებართვა არ არის გაცემული.')
        }
        const position = await Geolocation.getCurrentPosition({
          enableHighAccuracy: true,
          timeout: 12000
        })
        const coordinates = [
          position.coords.longitude,
          position.coords.latitude
        ]
        this.map.flyTo({ center: coordinates, zoom: 16 })
        if (this.marker) this.marker.setLngLat(coordinates)
        else {
          this.marker = new maplibregl.Marker({ color: '#48B7FF' })
            .setLngLat(coordinates)
            .addTo(this.map)
        }
        this.status = 'მდებარეობა განისაზღვრა.'
      } catch (error) {
        this.status = error && error.message
          ? error.message
          : 'მდებარეობის განსაზღვრა ვერ მოხერხდა.'
      } finally {
        this.locating = false
      }
    }
  }
}
</script>

<style>
@import "~maplibre-gl/dist/maplibre-gl.css";
</style>

<style scoped>
.map-card{overflow:hidden;background:#102544;border:1px solid rgba(82,145,225,.2);border-radius:16px;margin-bottom:14px}
.map-heading{height:58px;padding:0 12px 0 16px;display:flex;align-items:center;justify-content:space-between}
.map-heading strong{display:block;color:#F2F7FF;font-size:14px}
.map-heading small{display:block;color:#8EA8C9;font-size:10px;margin-top:3px}
.map-heading button{background:#1D4D82;color:#EAF4FF;border:1px solid rgba(72,183,255,.35);border-radius:9px;padding:9px 11px;font-size:11px;font-weight:700}
.map-heading button:disabled{opacity:.5}
.map-canvas{height:300px;width:100%;background:#07152B}
.map-status{margin:0;padding:9px 13px;color:#A8C6E8;font-size:11px;min-height:32px}
</style>
