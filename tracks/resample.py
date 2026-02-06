import click
import gpxpy
import pandas as pd
import numpy as np
from pathlib import Path
from datetime import timedelta

def resample_gpx(input_file, output_file, interval_seconds=1):
    # 1. Parse the GPX file
    with open(input_file, 'r') as gpx_file:
        gpx = gpxpy.parse(gpx_file)

    data = []
    for track in gpx.tracks:
        for segment in track.segments:
            for point in segment.points:
                data.append({
                    'time': point.time,
                    'latitude': point.latitude,
                    'longitude': point.longitude,
                    'elevation': point.elevation
                })

    # 2. Create DataFrame and set time as index
    df = pd.DataFrame(data)
    df.set_index('time', inplace=True)

    # 3. Resample to 1-second intervals and interpolate
    # 'S' stands for seconds
    resampled_df = df.resample(f'{interval_seconds}s').mean()
    
    # Use linear interpolation for coordinates and elevation
    resampled_df = resampled_df.interpolate(method='linear')

    # 4. Create a new GPX object for the output
    new_gpx = gpxpy.gpx.GPX()
    new_track = gpxpy.gpx.GPXTrack()
    new_gpx.tracks.append(new_track)
    new_segment = gpxpy.gpx.GPXTrackSegment()
    new_track.segments.append(new_segment)

    # 5. Populate the new GPX with interpolated points
    for time, row in resampled_df.iterrows():
        new_segment.points.append(
            gpxpy.gpx.GPXTrackPoint(
                latitude=row['latitude'],
                longitude=row['longitude'],
                elevation=row['elevation'] if not np.isnan(row['elevation']) else None,
                time=time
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
def main(input_file: str, output_file: str, time_interval: float):
    """ Resamples the GPX file"""
    if not output_file or output_file == '-':
        p = Path(input_file)
        output_file = str(p.with_name(f'{p.stem}_{time_interval}s{p.suffix}'))

    resample_gpx(input_file, output_file, time_interval)

if __name__ == '__main__':
    main()