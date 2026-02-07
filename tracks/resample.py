import math
import click
import gpxpy
import pandas as pd
import numpy as np
from pathlib import Path
from scipy.interpolate import UnivariateSpline
from typing import Tuple

def calculateBearing(pt_from: Tuple[float, float], pt_to: Tuple[float,float]) -> float:
  lat1 = pt_from[0] * math.pi / 180
  lat2 = pt_to[0] * math.pi / 180
  lonDelta = (pt_to[1] - pt_from[1]) * math.pi / 180

  x = math.sin(lonDelta) * math.cos(lat2);
  y = math.cos(lat1) * math.sin(lat2) - math.sin(lat1) * math.cos(lat2) * math.cos(lonDelta);
  
  bearing = math.atan2(x, y) * 180 / math.pi;
  return (bearing + 360) % 360

def resample_gpx(input_file: str, output_file: str, data_file: str = None, interval_seconds: int = 1):

    # Parse the GPX file
    with open(input_file, 'r') as gpx_file:
        gpx = gpxpy.parse(gpx_file)

    data = []
    for track in gpx.tracks:
        for segment in track.segments:
            for point in segment.points:
                data.append({
                    'latitude': point.latitude,
                    'longitude': point.longitude,
                    'elevation': point.elevation,
                    'time': point.time,
                })

    # Create DataFrame and set time as index
    df = pd.DataFrame(data)
    df.set_index('time', inplace=True)

    # Resample to 1-second intervals and interpolate
    # 'S' stands for seconds
    resampled_df = df.resample(f'{interval_seconds}s').mean()
    
    # Use linear interpolation for coordinates and elevation
    resampled_df = resampled_df.interpolate(method='linear')

    # Create the Smoothed Path (The "Guide Rail")
    # Increase 's' to make the turn start earlier and be more gradual
    # s_val = 1e-7
    # resampled_df['index'] = resampled_df.reset_index().reset_index().index
    # spl_lat = UnivariateSpline(resampled_df['index'], resampled_df['latitude'], s=s_val)
    # spl_lon = UnivariateSpline(resampled_df['index'], resampled_df['longitude'], s=s_val)

    # # Calculate Smoothed Guidance looking for 5 seconds ahead
    # lookahead = 5 
    # resampled_df['gui_latitude'] = spl_lat(resampled_df['index'] + lookahead)
    # resampled_df['gui_longitude'] = spl_lon(resampled_df['index'] + lookahead)

    # # Calculate the bearing from CURRENT real position to FUTURE smooth position
    # resampled_df['bearing'] = resampled_df.apply(
    #     lambda r: calculateBearing((r['latitude'], r['longitude']), (r['gui_latitude'], r['gui_longitude'])), 
    #     axis=1
    # )

    # Calculate the bearing from one point to the next
    shifted_df = resampled_df \
        .shift(-1) \
        .rename(columns={'latitude': 'next_latitude', 'longitude': 'next_longitude'}) \
        .drop(columns='elevation')
    
    resampled_df = pd.concat([resampled_df, shifted_df], axis=1)
    resampled_df['bearing'] = resampled_df.apply(
        lambda r: calculateBearing((r['latitude'], r['longitude']), (r['next_latitude'], r['next_longitude'])), 
        axis=1,
    ) \
    .fillna(0.0)
    resampled_df['index'] = resampled_df.reset_index().reset_index().index

    # Build the derivative function of bearing angle
    unwrapped_bearing = np.unwrap(np.radians(resampled_df['bearing']))
    bearing_spline = UnivariateSpline(resampled_df['index'], unwrapped_bearing, s=0.5)
    bearing_rate_func = bearing_spline.derivative(n=1)

    # Convert to a "Look Direction" in Degrees
    reaction_time = 3.0 
    resampled_df['look_direction_offset'] = np.degrees(bearing_rate_func(resampled_df['index'])) * reaction_time

    # Calculate the absolute Target Heading
    resampled_df['gaze_bearing'] = (resampled_df['bearing'] + resampled_df['look_direction_offset'].clip(-45, 45))

    # Save the data
    if data_file:
        resampled_df.to_csv(data_file)

    # Create a new GPX object for the output
    new_gpx = gpxpy.gpx.GPX()
    new_track = gpxpy.gpx.GPXTrack()
    new_gpx.tracks.append(new_track)
    new_segment = gpxpy.gpx.GPXTrackSegment()
    new_track.segments.append(new_segment)

    # Populate the new GPX with interpolated points
    for time, row in resampled_df.iterrows():
        new_segment.points.append(
            gpxpy.gpx.GPXTrackPoint(
                latitude=row['latitude'],
                longitude=row['longitude'],
                # elevation=row['elevation'] if not pd.isna(row['elevation']) else None,
                elevation=row['look_direction_offset'] if not pd.isna(row['look_direction_offset']) else None,
                time=time,
            )
        )

    # Write to file
    with open(output_file, 'w') as f:
        f.write(new_gpx.to_xml())

@click.command
@click.argument('input_file', type=click.Path(exists=True, dir_okay=False), required=True)
@click.argument('output_file', type=click.Path(dir_okay=False), default='-')
@click.option('-t', '--time', 'time_interval', type=click.IntRange(1, 5), 
              default=1, show_default=True,
              help='Resampling time interval')
@click.option('-d', '--data', 'data_file', type=click.Path(dir_okay=False),
              help='Save calculation data to the file (CSV)')
def main(input_file: str, output_file: str, data_file: str, time_interval: float):
    """ Resamples the GPX file"""
    if not output_file or output_file == '-':
        p = Path(input_file)
        output_file = str(p.with_name(f'{p.stem}_{time_interval}s{p.suffix}'))

    resample_gpx(input_file, output_file, data_file, time_interval)

if __name__ == '__main__':
    main()