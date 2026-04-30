from flask import Flask, request, jsonify
from flask_cors import CORS
import re
from model import analyze_interview_paragraph

app = Flask(__name__)
CORS(app) 

@app.route("/analyze-confidence", methods=["POST"])
def analyze_confidence():

    data = request.json
    transcript = data.get("text", "")

    if not transcript.strip():
        return jsonify({"error": "Empty input"}), 400

    clean_text = re.sub(r'\[pause:.*?\]', '', transcript)

    result = analyze_interview_paragraph(clean_text)

    return jsonify(result)


if __name__ == "__main__":
    app.run(debug=True)