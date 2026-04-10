"""
Quiz of the Week – Score Server
Run: python server.py
Scores are saved to scores.json and shared across all users/sessions.
"""
from flask import Flask, jsonify, request
from flask_cors import CORS
import json
import os

app = Flask(__name__)
CORS(app)

SCORES_FILE = os.path.join(os.path.dirname(__file__), 'scores.json')
MAX_SCORES = 100


def load_scores():
    if os.path.exists(SCORES_FILE):
        with open(SCORES_FILE) as f:
            return json.load(f)
    return []


def save_scores(scores):
    with open(SCORES_FILE, 'w') as f:
        json.dump(scores, f, indent=2)


@app.route('/scores', methods=['GET'])
def get_scores():
    return jsonify(load_scores())


@app.route('/scores', methods=['POST'])
def add_score():
    data = request.get_json()
    name = data.get('name', '').strip()
    score = int(data.get('score', 0))
    if not name:
        return jsonify({'error': 'name required'}), 400
    scores = load_scores()
    scores.append({'name': name, 'score': score})
    scores.sort(key=lambda x: x['score'], reverse=True)
    scores = scores[:MAX_SCORES]
    save_scores(scores)
    return jsonify({'ok': True})


if __name__ == '__main__':
    print('Score server running at http://localhost:8765')
    app.run(port=8765, debug=False)
