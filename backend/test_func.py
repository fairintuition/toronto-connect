import unittest
import datetime
from func import purge_expired_events

class TestFuncPipeline(unittest.TestCase):
    def test_purge_expired_events(self):
        # Create a mock list of events
        today_str = datetime.date.today().strftime("%Y-%m-%d")
        yesterday_str = (datetime.date.today() - datetime.timedelta(days=1)).strftime("%Y-%m-%d")
        tomorrow_str = (datetime.date.today() + datetime.timedelta(days=1)).strftime("%Y-%m-%d")
        
        mock_events = [
            {"title": "Active Tomorrow", "end_date": tomorrow_str},
            {"title": "Active Today", "end_date": today_str},
            {"title": "Expired Yesterday", "end_date": yesterday_str},
            {"title": "No date specified"},
            {"title": "Only start date tomorrow", "start_date": tomorrow_str},
            {"title": "Only start date yesterday", "start_date": yesterday_str}
        ]
        
        # Call the purge function
        active_events = purge_expired_events(mock_events)
        
        # Verify counts
        # Active Tomorrow (Yes)
        # Active Today (Yes)
        # Expired Yesterday (No)
        # No date (Yes - fallback to keep)
        # Only start date tomorrow (Yes)
        # Only start date yesterday (No)
        self.assertEqual(len(active_events), 4)
        
        titles = [e["title"] for e in active_events]
        self.assertIn("Active Tomorrow", titles)
        self.assertIn("Active Today", titles)
        self.assertNotIn("Expired Yesterday", titles)
        self.assertIn("No date specified", titles)
        self.assertIn("Only start date tomorrow", titles)
        self.assertNotIn("Only start date yesterday", titles)

if __name__ == "__main__":
    unittest.main()
