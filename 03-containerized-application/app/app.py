from flask import Flask 

app = Flask(__name__)

@app.route("/health")
def health():
    return {"status": "healthy"}

@app.route("/")
def home():
    return "Welcome to Northstar Container Services v2"

