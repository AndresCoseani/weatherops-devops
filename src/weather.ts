const forecasts = new Map([
  ['cordoba', { city: 'Cordoba', temperatureC: 24, condition: 'sunny' }],
  ['buenos aires', { city: 'Buenos Aires', temperatureC: 21, condition: 'cloudy' }],
  ['mendoza', { city: 'Mendoza', temperatureC: 26, condition: 'clear' }],
]);

export function getWeather(city: string) {
  const key = city.trim().toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replace(/\s+/g, ' ');
  const forecast = forecasts.get(key);
  if (forecast) return { ...forecast, source: 'simulated' };
}
