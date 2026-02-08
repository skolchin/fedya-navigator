import cv2
import click
from ultralytics import YOLO


def postprocess_video(video_file: str, face_model_file: str, obj_model_file: str, output_file: str, show: bool = True):
    # Load your face model
    blur_model = YOLO(face_model_file)
    oiv_model = YOLO(obj_model_file)

    # Open your video
    cap = cv2.VideoCapture(video_file)
    w, h, fps = (int(cap.get(x)) for x in (3, 4, 5))
    out = cv2.VideoWriter(output_file, cv2.VideoWriter_fourcc(*'mp4v'), fps, (w, h)) if output_file else None

    while cap.isOpened():
        success, frame = cap.read()
        if not success: break

        # Predict and blue faces
        results = blur_model.predict(frame, conf=0.25, show_boxes=False)
        for r in results:
            for box in r.boxes.xyxy:
                x1, y1, x2, y2 = map(int, box)
                x1, y1, x2, y2 = max(0, x1), max(0, y1), min(w, x2), min(h, y2)
                
                face_roi = frame[y1:y2, x1:x2]
                blurred_roi = cv2.GaussianBlur(face_roi, (99, 99), 30)
                # frame[y1:y2, x1:x2] = cv2.addWeighted(face_roi, 0.6, blurred_roi, 0.4, 0)
                frame[y1:y2, x1:x2] = blurred_roi

        # Predict and show object labels
        results = oiv_model.predict(frame, conf=0.25, classes=None)
        for r in results:
            frame = r.plot(boxes=True, conf=False, line_width=1, font_size=0.5)

        # Save and Show (No boxes will ever appear here)
        if out:
            out.write(frame)
        if show:
            cv2.imshow("Processed", frame)
            if cv2.waitKey(1) & 0xFF == ord('q'): break

    cap.release()
    if out:
        out.release()
    cv2.destroyAllWindows()

@click.command()
@click.argument('video_file', type=click.Path(exists=True, dir_okay=False), default="./demo_5fps.mp4")
@click.option('-f', '--face', 'face_model_file', type=click.Path(exists=True, dir_okay=False), 
              default='./models/yolov8l-face-lindevs.pt', show_default=True,
              help='Face detection model file name')
@click.option('-m', '--model', 'detect_model_file', type=click.Path(exists=True, dir_okay=False), 
              default='./models/yolov8l-oiv7.pt', show_default=True,
              help='Object detection model file name')
@click.option('-o', '--output', 'output_file', type=click.Path(dir_okay=False),
              help='Output file')
@click.option('-s', '--silent', 'silent_flag', is_flag=True, help='No display')
def main(video_file: str, face_model_file: str, detect_model_file: str, output_file: str, silent_flag: bool):
    postprocess_video(video_file, face_model_file, detect_model_file, output_file, not silent_flag)

if __name__ == '__main__':
    main()