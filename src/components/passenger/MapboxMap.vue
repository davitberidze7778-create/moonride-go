<template>
  <section class="mapbox-map-card" aria-label="Mapbox რუკა">
    <div class="map-frame">
      <div ref="mapContainer" class="map-canvas"></div>
      <div v-if="!hasToken || mapError" class="map-message">
        <strong>რუკა დროებით მიუწვდომელია</strong>
        <span>{{ mapError || 'სცადე მოგვიანებით.' }}</span>
        <button v-if="hasToken" type="button" class="map-retry-button" @click.stop="retryMap">ხელახლა ცდა</button>
      </div>
      <div v-else-if="mapLoading" class="map-loading" aria-label="რუქა იტვირთება">
        <span class="map-spinner"></span>
        <span>რუკა იტვირთება...</span>
      </div>
      <div v-if="mapWarning && mapLoaded" class="map-route-warning">{{ mapWarning }}</div>
      <div v-if="routeError && mapLoaded" class="map-route-warning">{{ routeError }}</div>
      <div v-if="mapLoaded" class="map-map-controls" aria-label="რუკის მართვა">
        <button type="button" class="map-action-button map-zoom-button" aria-label="რუკის გადიდება" title="გადიდება" @click.stop="zoomIn">+</button>
        <button type="button" class="map-action-button map-zoom-button" aria-label="რუკის დაპატარავება" title="დაპატარავება" @click.stop="zoomOut">−</button>
        <button type="button" class="map-action-button map-location-button" aria-label="ჩემს მდებარეობაზე დაბრუნება" title="ჩემი მდებარეობა" @click.stop="recenter"><span aria-hidden="true">◎</span></button>
      </div>
    </div>
  </section>
</template>

<script>
import mapboxgl from 'mapbox-gl'
import 'mapbox-gl/dist/mapbox-gl.css'

const mapboxToken = (process.env.VUE_APP_MAPBOX_PUBLIC_TOKEN || '').trim()

export default {
  name: 'MapboxMap',
  data() {
    return {
      hasToken: Boolean(mapboxToken),
      mapLoading: false,
      mapLoaded: false,
      mapError: '',
      mapWarning: '',
      routeError: ''
    }
  },
  mounted() {
    this._mapboxMap = null
    this._userMarker = null
    this._waypointMarkers = []
    this._pendingPosition = null
    this._lastUserPosition = null
    this._resizeObserver = null
    this._resizeFrame = null
    this._mapLoadHandled = false
    this._boundResize = () => this.scheduleMapResize(true)
    this._boundVisibilityChange = () => {
      if (!document.hidden) this.scheduleMapResize(true)
    }
    window.addEventListener('resize', this._boundResize, { passive: true })
    window.addEventListener('orientationchange', this._boundResize, { passive: true })
    window.addEventListener('pageshow', this._boundResize, { passive: true })
    if (window.visualViewport) window.visualViewport.addEventListener('resize', this._boundResize, { passive: true })
    document.addEventListener('visibilitychange', this._boundVisibilityChange)
  },
  beforeDestroy() {
    window.removeEventListener('resize', this._boundResize)
    window.removeEventListener('orientationchange', this._boundResize)
    window.removeEventListener('pageshow', this._boundResize)
    if (window.visualViewport) window.visualViewport.removeEventListener('resize', this._boundResize)
    document.removeEventListener('visibilitychange', this._boundVisibilityChange)
    if (this._resizeObserver) this._resizeObserver.disconnect()
    if (this._resizeFrame !== null && this._resizeFrame !== undefined) window.cancelAnimationFrame(this._resizeFrame)
    if (this._userMarker) this._userMarker.remove()
    this.clearWaypointMarkers()
    if (this._mapboxMap) this._mapboxMap.remove()
    this._mapboxMap = null
  },
  methods: {
    initializeMap(initialPosition) {
      if (this._mapboxMap) {
        this.scheduleMapResize()
        return
      }
      if (!this.hasToken) {
        this.mapError = 'Mapbox-ის კონფიგურაცია დროებით მიუწვდომელია.'
        return
      }
      const center = Array.isArray(initialPosition) && initialPosition.length === 2
        ? [Number(initialPosition[0]), Number(initialPosition[1])]
        : null
      if (!center || !center.every(Number.isFinite)) return

      this.mapLoading = true
      this.mapLoaded = false
      this.mapError = ''
      this.mapWarning = ''
      this.routeError = ''
      this._mapLoadHandled = false
      try {
        mapboxgl.accessToken = mapboxToken
        this._mapboxMap = new mapboxgl.Map({
          container: this.$refs.mapContainer,
          style: 'mapbox://styles/mapbox/dark-v11',
          center,
          zoom: 14,
          minZoom: 4,
          maxZoom: 20,
          pitch: 0,
          bearing: 0,
          attributionControl: true,
          cooperativeGestures: false
        })
        this._mapboxMap.addControl(new mapboxgl.NavigationControl({ showCompass: false }), 'top-right')
        this._mapboxMap.on('load', () => this.handleMapLoad())
        this._mapboxMap.on('error', event => this.handleMapError(event))
        if (typeof ResizeObserver !== 'undefined' && this.$refs.mapContainer) {
          this._resizeObserver = new ResizeObserver(() => this.scheduleMapResize())
          this._resizeObserver.observe(this.$refs.mapContainer)
        }
      } catch (error) {
        this.mapLoading = false
        this.mapError = 'Mapbox რუკის ჩატვირთვა ვერ მოხერხდა. შეამოწმე ინტერნეტი და სცადე თავიდან.'
      }
    },
    handleMapLoad() {
      if (this._mapLoadHandled) return
      this._mapLoadHandled = true
      this.mapLoaded = true
      this.mapLoading = false
      this.mapError = ''
      this.mapWarning = ''
      this.routeError = ''
      this.scheduleMapResize(true)
      if (this._pendingPosition) {
        this.applyUserLocation(this._pendingPosition)
        this._pendingPosition = null
      }
    },
    handleMapError(event) {
      const error = event && event.error ? event.error : event
      const status = error && (error.status || (error.response && error.response.status))
      const friendly = status === 401 || status === 403
        ? 'Mapbox რუკის ავტორიზაცია ვერ მოხერხდა. შეამოწმე საჯარო Token.'
        : status === 429
          ? 'რუკის მოთხოვნების ლიმიტი დროებით ამოიწურა.'
          : 'რუკის მონაცემების ჩატვირთვა შეფერხდა. შეამოწმე ინტერნეტი.'
      if (this.mapLoaded) this.mapWarning = friendly
      else {
        this.mapLoading = false
        this.mapError = friendly
      }
    },
    setUserLocation(longitude, latitude) {
      const lng = Number(longitude)
      const lat = Number(latitude)
      if (!Number.isFinite(lng) || !Number.isFinite(lat)) return false
      this._pendingPosition = [lng, lat]
      this._lastUserPosition = [lng, lat]
      if (!this._mapboxMap) {
        this.initializeMap(this._pendingPosition)
        return Boolean(this._mapboxMap)
      }
      if (this.mapLoaded) {
        this.applyUserLocation(this._pendingPosition)
        this._pendingPosition = null
      }
      return true
    },
    async reverseLookup(longitude, latitude) {
      if (!this.hasToken) throw new Error('რუკა დროებით მიუწვდომელია.')
      const url = new URL('https://api.mapbox.com/search/geocode/v6/reverse')
      url.searchParams.set('longitude', String(Number(longitude)))
      url.searchParams.set('latitude', String(Number(latitude)))
      url.searchParams.set('language', 'ka,en')
      url.searchParams.set('permanent', 'true')
      url.searchParams.set('access_token', mapboxToken)
      const response = await fetch(url.toString())
      if (!response.ok) throw new Error('Mapbox მისამართის ამოცნობა ვერ მოხერხდა.')
      const data = await response.json()
      const properties = data && data.features && data.features[0] && data.features[0].properties
      return properties && (properties.full_address || properties.name) || 'მისამართი ვერ ამოვიცანით — შეასწორე რუკაზე.'
    },
    async searchAddress(query, bias) {
      if (!this.hasToken) throw new Error('Mapbox Token მიუწვდომელია.')
      const clean = String(query || '').trim()
      if (clean.length < 2) throw new Error('მისამართის საძიებლად შეიყვანე მინიმუმ ორი სიმბოლო.')
      const url = new URL('https://api.mapbox.com/search/geocode/v6/forward')
      url.searchParams.set('q', clean)
      url.searchParams.set('limit', '6')
      url.searchParams.set('types', 'address,street,place,neighborhood,locality,postcode')
      url.searchParams.set('permanent', 'true')
      url.searchParams.set('language', 'en')
      url.searchParams.set('access_token', mapboxToken)
      if (Array.isArray(bias) && bias.length === 2) url.searchParams.set('proximity', bias.join(','))
      const response = await fetch(url.toString())
      if (!response.ok) throw new Error('Mapbox მისამართის ძებნა ვერ მოხერხდა.')
      const data = await response.json()
      const feature = data && data.features && data.features[0]
      if (!feature) throw new Error('ამ მისამართისთვის შედეგი ვერ მოიძებნა.')
      const coordinates = feature.geometry && feature.geometry.coordinates
      const properties = feature.properties || {}
      const longitude = Array.isArray(coordinates) ? Number(coordinates[0]) : Number(properties.coordinates && properties.coordinates.longitude)
      const latitude = Array.isArray(coordinates) ? Number(coordinates[1]) : Number(properties.coordinates && properties.coordinates.latitude)
      if (!Number.isFinite(longitude) || !Number.isFinite(latitude)) throw new Error('ამ მისამართისთვის კოორდინატები ვერ მოიძებნა.')
      return {
        coordinates: [longitude, latitude],
        address: properties.full_address || properties.name || properties.place_formatted || clean
      }
    },
    async routeBetween(locations) {
      if (!this.mapLoaded || !this._mapboxMap) throw new Error('რუკა ჯერ იტვირთება. სცადე ხელახლა.')
      if (!Array.isArray(locations) || locations.length < 2 || locations.length > 25) {
        throw new Error('მარშრუტისთვის საჭიროა საწყისი და საბოლოო წერტილი.')
      }
      const coordinates = locations.map(point => {
        if (!Array.isArray(point) || point.length !== 2 || !point.every(Number.isFinite)) {
          throw new Error('მარშრუტის კოორდინატები არასწორია.')
        }
        return point.join(',')
      }).join(';')
      const url = new URL('https://api.mapbox.com/directions/v5/mapbox/driving-traffic/' + coordinates)
      url.searchParams.set('access_token', mapboxToken)
      url.searchParams.set('geometries', 'geojson')
      url.searchParams.set('overview', 'full')
      url.searchParams.set('steps', 'true')
      url.searchParams.set('annotations', 'distance,duration,congestion')
      const response = await fetch(url.toString())
      if (!response.ok) throw new Error('Mapbox მარშრუტი ვერ გამოითვალა.')
      const data = await response.json()
      const route = data && data.routes && data.routes[0]
      if (!route || !route.geometry || !Array.isArray(route.geometry.coordinates)) {
        throw new Error('მარშრუტი ვერ გამოითვალა. გადაამოწმე მისამართები.')
      }
      const map = this._mapboxMap
      const sourceId = 'moonride-route-source'
      const layerId = 'moonride-route-layer'
      const feature = { type: 'Feature', properties: {}, geometry: route.geometry }
      if (map.getLayer(layerId)) map.removeLayer(layerId)
      if (map.getSource(sourceId)) map.removeSource(sourceId)
      map.addSource(sourceId, { type: 'geojson', data: feature })
      map.addLayer({
        id: layerId,
        type: 'line',
        source: sourceId,
        layout: { 'line-join': 'round', 'line-cap': 'round' },
        paint: { 'line-color': '#168BFF', 'line-width': 6, 'line-opacity': 0.95 }
      })
      this.clearWaypointMarkers()
      locations.forEach((point, index) => {
        const color = index === 0 ? '#32C987' : index === locations.length - 1 ? '#FFB52E' : '#4B9BFF'
        this._waypointMarkers.push(new mapboxgl.Marker({ color }).setLngLat(point).addTo(map))
      })
      const bounds = new mapboxgl.LngLatBounds()
      route.geometry.coordinates.forEach(point => bounds.extend(point))
      map.fitBounds(bounds, { padding: 48, duration: 500, maxZoom: 16 })
      return {
        distance: route.distance,
        duration: route.duration,
        distanceKm: Number((route.distance / 1000).toFixed(3)),
        durationMinutes: Number((route.duration / 60).toFixed(2))
      }
    },
    clearWaypointMarkers() {
      if (this._waypointMarkers) this._waypointMarkers.forEach(marker => marker.remove())
      this._waypointMarkers = []
    },
    scheduleMapResize(force) {
      if (!this._mapboxMap || this._resizeFrame !== null) return
      this._resizeFrame = window.requestAnimationFrame(() => {
        this._resizeFrame = null
        const map = this._mapboxMap
        const container = this.$refs.mapContainer
        if (!map || !container || document.hidden) return
        if (container.clientWidth && container.clientHeight) {
          map.resize()
          if (force && typeof map.triggerRepaint === 'function') map.triggerRepaint()
        }
      })
    },
    zoomIn() {
      if (this._mapboxMap && this.mapLoaded) this._mapboxMap.zoomIn({ duration: 160 })
    },
    zoomOut() {
      if (this._mapboxMap && this.mapLoaded) this._mapboxMap.zoomOut({ duration: 160 })
    },
    retryMap() {
      const position = this._lastUserPosition || this._pendingPosition
      if (this._resizeObserver) {
        this._resizeObserver.disconnect()
        this._resizeObserver = null
      }
      if (this._resizeFrame !== null && this._resizeFrame !== undefined) {
        window.cancelAnimationFrame(this._resizeFrame)
        this._resizeFrame = null
      }
      if (this._userMarker) this._userMarker.remove()
      this._userMarker = null
      this.clearWaypointMarkers()
      if (this._mapboxMap) this._mapboxMap.remove()
      this._mapboxMap = null
      this._mapLoadHandled = false
      this.mapLoaded = false
      this.mapLoading = false
      this.mapError = ''
      this.mapWarning = ''
      if (position) this.initializeMap(position)
    },
    recenter() {
      if (this._lastUserPosition) this.applyUserLocation(this._lastUserPosition)
    },
    applyUserLocation(position) {
      const map = this._mapboxMap
      if (!map) return
      this._lastUserPosition = position.slice()
      if (!this._userMarker) this._userMarker = new mapboxgl.Marker({ color: '#1769D2' }).setLngLat(position).addTo(map)
      else this._userMarker.setLngLat(position)
      map.easeTo({ center: position, zoom: 15, duration: 450, essential: true })
      this.scheduleMapResize()
    }
  }
}
</script>

<style scoped>
.mapbox-map-card { margin:0 0 17px; overflow:hidden; border:1px solid rgba(82,145,225,.2); border-radius:17px; background:#102544; }
.map-frame { position:relative; width:100%; height:270px; overflow:hidden; background:#0B1B30; }
.map-canvas { position:absolute; inset:0; width:100%; height:100%; min-height:270px; }
.map-message,.map-loading { position:absolute; inset:0; z-index:4; display:flex; flex-direction:column; align-items:center; justify-content:center; gap:9px; padding:18px; text-align:center; color:#e3e9f5; background:rgba(7,20,38,.92); font-size:12px; }
.map-message strong { font-size:13px; }
.map-retry-button { padding:9px 14px; border-radius:9px; background:#1769D2; color:#fff; font-weight:800; }
.map-spinner { width:27px; height:27px; border:3px solid rgba(255,255,255,.18); border-top-color:#4B9BFF; border-radius:50%; animation:mapbox-spin .8s linear infinite; }
@keyframes mapbox-spin { to { transform:rotate(360deg); } }
.map-route-warning { position:absolute; left:9px; right:9px; top:9px; z-index:3; padding:8px 10px; border-radius:8px; color:#fff; background:rgba(110,45,20,.9); font-size:10px; }
.map-map-controls { position:absolute; right:10px; bottom:12px; z-index:3; display:flex; flex-direction:column; gap:6px; }
.map-action-button { display:flex; align-items:center; justify-content:center; width:36px; height:36px; border-radius:10px; background:#102E4D; color:#fff; font-size:21px; font-weight:800; box-shadow:0 3px 12px rgba(0,0,0,.35); }
.map-location-button { color:#4B9BFF; }
</style>
