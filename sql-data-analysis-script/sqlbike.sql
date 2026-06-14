use bike_sharing_service;
-- Data Exploration and quality assesment

select * from final_weather_data limit 100;
select * from final_bikes_data limit 100;
select * from final_maintenance_data limit 100;
select * from final_revenue_data limit 100;
select * from final_stations_data limit 100;
select * from final_trips_data limit 100 ;
select * from final_users_data limit 100 ;


set sql_safe_updates = 0;


--- data cleaning ( found that stationID in final_station_data is having 22000 added to some of the data)
update final_stations_data set station_id = right(station_id,3);


--- finding duplicates
select Bike_ID, count(*) from final_bikes_data group by bike_id having count(bike_id) >1;  --- No duplicates found


--- finding missing values in trip_data  as it can compromise the the anaysis
select sum(case when Start_Time is null or End_Time is null then 1 else 0 end ) sum_of_time,
sum(case when  User_ID is null then 1 else 0 end) sum_of_user_id from final_trips_data;  --- found no missing data. 


--- finding how many  rider  across rider type=
select ride_type, count(user_id) total_rider from Final_trips_data group by ride_type;


--- checking duplicate trip_id as this may because of system error or multipe retry as this can create false peak hour .
with duplicatex as 
(select * , row_number() over (partition by trip_id, user_id,start_time,bike_id) as duplicates from final_trips_data) 
select * from duplicatex where duplicates >1; --- no duplicate found 


--- cheking the missing user data to find out where the missing data is concentrated.
select *  from final_trips_data where user_id ='';
select * from final_trips_data where user_id is null;--- no user id is blank or null


--- checking the trip detail that we dont have any - ve duration of any trip
select trip_id from final_trips_data where trip_duration_min < 0;--- no duration error found


---- data analysis
--- check the hours where peak demand is there (( average - 2083.33))

with peakofpeak as (select hour(start_time) as Hour_of_the_day, count(*) as total_trip_by_hour from final_trips_data 
group by hour(start_time) order by hour(start_time) asc)
select hour_of_the_day , total_trip_by_hour ,
 case 
	when total_trip_by_hour > (select avg(total_trip_by_hour) from peakofpeak) then 'Peak'
    else 'Off-Peak'
    end as Peak_Off_Peak from peakofpeak;--- late night ,mid-day, early morning the ride density is bellow average


 --- checking trip duration on weekdays and weekend.
 
select 
case 
	when weekday(start_time) in (0,1,2,3,4) then 'Weekday' 
    else 'Weekend' 
    end as  Day_Type, count(*) Total_Rides, avg(trip_duration_min) Avg_Trip_Duration,
    case when weekday(start_time) in (0,1,2,3,4) then 'Work commuter' 
    else 'Leisure trips' 
    end as Main_Ride_Purpose
from final_trips_data group by (case 
	when weekday(start_time) in (0,1,2,3,4) then 'Weekday' 
    else 'Weekend' 
    end), (case when weekday(start_time) in (0,1,2,3,4) then 'Work commuter' 
    else 'Leisure trips' 
    end );--- the total rides in weekends reduces but the the average commutation time increases beyound the weekdays 

--- station wise congestion 
with cte1 as (select start_station_id as Station_Id , count(start_station_id) as Total_Departure from final_trips_data group by start_station_id),
cte2 as (select end_station_id , count(end_station_id) as Total_Arival from final_trips_data group by end_station_id),
cte3 as (select cte1.station_id as Station_id, cte1.total_departure as Total_Departure, cte2.total_arival as Total_Arival from cte1 join cte2 on cte1.station_id=cte2.end_station_id)
select Station_Id, Total_Departure,Total_Arival, abs(total_departure-total_arival) as Net_Usage from cte3 order by Station_Id asc;

--- peak-hour trips compare to off-peak trips in terms of duration and distance( taking peakofpeak as avg(total_trip_by_hour)=2083.3).

with peakofpeak as 
(select hour(start_time) as Hour_of_the_day, count(*) as total_trip_by_hour from final_trips_data 
group by hour(start_time) order by hour(start_time) asc),
averagex as (select Hour_of_the_day,
case 
	when total_trip_by_hour > (select avg(total_trip_by_hour) from peakofpeak) then 'Peak Hours'
    else 'Off-Peak'
    end as Time_period,
case 
	when total_trip_by_hour > (select avg(total_trip_by_hour) from peakofpeak) then 'Commute'
    else 'Leisure'
    end as Primary_Raider_Type
    from peakofpeak
    )
    select a.Time_period as Time_period, round(avg(f.Trip_Duration_Min),2) as Avg_Trip_Duration,round(avg(f.Distance_KM),2) as Avg_Trip_Distance,
    a.primary_raider_type as Primary_Raider_Type from final_trips_data as f join averagex as a on hour(f.start_time) = a.hour_of_the_day 
    group by a.time_period , a.primary_raider_type; --- so the comute as well as lesiure remaining nearly the same that means over all average of time travel as distance remains same and people commute for most probabliy smaller distances.
    
--- stations experiencing peak-hour demand patterns that differ from standard commuter trends

with demandpattern as (select start_station_id , hour(start_time) hourly_usage, count(*) as total_rider from final_trips_data 
group by start_station_id,hour(start_time) order by start_station_id asc,hour(start_time) asc),
rankingpeak as ( select start_station_id, hourly_usage, total_rider , row_number() over(partition by start_station_id order by total_rider desc) as ranking from demandpattern),
final as (select start_station_id, hourly_usage, total_rider from rankingpeak where ranking=1)
select start_station_id, hourly_usage, total_rider, case when hourly_usage in (7,8,9,17,18,19) then 'No' else 'Yes' end as Unusual_peak_pattern from final;

--- ride behavior differ across user types 
select Ride_Type , round(avg(trip_duration_min),2) as Avg_Duration, round(avg(Distance_KM),2) as Avg_Distance, count(*) as Total_Trips
from final_trips_data group by Ride_type; --- casual rider take more ride than the subscribers(yearly or monthly) combined as well as there average duration is also very much than subscribers.

--- user segments ride most frequently.
with users as 
(select User_ID ,Ride_Type  ,count(*) as Total_Trips ,round(sum(Distance_KM),2) as Total_distance 
from final_trips_data group by user_id,ride_type)
select User_ID, Ride_type, Total_Trips ,Total_Distance 
from users order by total_trips desc,Total_Distance desc;--- Subscribers ride more often and show higher long-term engagement than casual users—helping the business to  focus more on retaining and rewarding the subscribers.

--- does users vary in their preference for time-of-day travel.
select hour(start_time) as Start_Time , Ride_Type, count(*) as Trip_Count 
from final_trips_data group by hour(start_time),Ride_Type order by start_Time asc,ride_type asc ;-- in subscribes cluster around peak hours where as casual rider in offpeak hour.

--- Predictive maintanence and longetivity.
with cte as (select i.Issue_reported as Issue_Reported ,
 count(*) as Total_Occurances ,
 f.Start_Station_ID as Station_id ,
case 
	when month(i.Maintenance_Date) in (12,1,2) then 'Winter'
	when month(i.Maintenance_Date) in (3,4,5) then 'Spring'
    when month(i.Maintenance_Date) in (6,7,8) then 'Summer'
    when month(i.Maintenance_Date) in (9,10,11) then 'Autumn'
    end as peak_month
 from final_maintenance_data as i join Final_trips_data as f on i.Bike_ID = f.Bike_ID group by issue_reported, station_id,peak_month),
 ranked as ( select * , row_number() over(partition by peak_month,station_id order by total_occurances desc) as rnk from cte) 
 select Issue_Reported,
  Total_Occurances,
  Station_ID,
  Peak_Month from ranked where rnk = 1 order by total_occurances desc;
 
 --- Is maintenance downtime affect bike availability at stations.
 select f.Start_Station_ID as Station_id, 
 avg(m.Downtime_Hours) as Avg_Down_Time, 
 count(distinct m.bike_id) as number_of_bikes 
 from Final_trips_data as f 
 join final_maintenance_data as m on m.bike_id=f.bike_id 
 group by station_id order by station_id;  ---  so we have the average down time and the number of bikes whaich are not availabe
 
 select bike_id , count(*) as Total_breakdown, avg(Downtime_hours) as avg_downtime  from final_maintenance_data group by bike_id;
 
 --- does maintenance history correlate with trip characteristics 
 with downtime as 
 ( select bike_id , count(*) as Total_breakdown, avg(Downtime_hours) as avg_downtime  from final_maintenance_data group by bike_id),
 regular as
 (select bike_id , ROUND(avg(distance_km),2) as avg_distance, round(avg(trip_duration_min),2) as avg_duration from final_trips_data group by bike_id)
 select d.bike_id as Bike_Id ,b.Bike_Type as Bike_type, r.avg_distance as Avg_Distance , r.avg_duration as Avg_Duration ,d.total_breakdown as Total_Breakdown
 from downtime d join regular r on d.bike_id = r.bike_id join final_bikes_data as b on b.bike_id = d.bike_id
 order by Total_Breakdown desc,Avg_Duration desc; --- this will show the breakdown acoording to the bike.
 
 --- comparing the breakdown among electic and standard.
 with downtime as 
 ( select bike_id , count(*) as Total_breakdown, avg(Downtime_hours) as avg_downtime  from final_maintenance_data group by bike_id),
 regular as
 (select bike_id , ROUND(avg(distance_km),2) as avg_distance, round(avg(trip_duration_min),2) as avg_duration from final_trips_data group by bike_id)
 select
  b.Bike_Type AS Bike_Type,
  ROUND(AVG(r.avg_distance),2) AS Avg_Distance,
  ROUND(AVG(r.avg_duration),2) AS Avg_Duration, 
  SUM(d.total_breakdown) AS Total_Breakdown,
  COUNT(DISTINCT d.bike_id) AS Num_Bikes
FROM downtime d
JOIN regular r ON d.bike_id = r.bike_id
JOIN final_bikes_data b ON b.bike_id = d.bike_id
GROUP BY b.Bike_Type
ORDER BY Total_Breakdown DESC; ----- from this we can see that the standard bikes have double the number of breakdowns while the avg distance and avg duration remaning the same.

--- revenue stats 
select User_ID , round(sum(Total_fare),2) Total_Revenue from final_revenue_data group by User_ID order by Total_Revenue desc; --- this gives the users who are spending much

--- revenue by station.

WITH user_trip_counts AS (SELECT User_ID, COUNT(*) AS trip_count FROM final_trips_data GROUP BY User_ID),
fare_per_trip AS (SELECT r.User_ID, r.Total_Fare,u.trip_count,(r.Total_Fare / u.trip_count) AS avg_revenue_per_trip 
FROM final_revenue_data r jOIN user_trip_counts u ON r.User_ID = u.User_ID)
SELECT 
  t.Start_Station_ID AS Station_ID, ROUND(SUM(f.avg_revenue_per_trip),2) AS Total_Revenue FROM  final_trips_data t
JOIN fare_per_trip f ON t.User_ID = f.User_ID
GROUP BY t.Start_Station_ID ORDER BY Total_Revenue DESC; --- this will give the station which are generating maximum revenue.

---- revenue generation by vehicle type.

WITH user_trip_counts AS (SELECT User_ID, COUNT(*) AS trip_count FROM final_trips_data GROUP BY User_ID),
fare_per_trip AS (SELECT r.User_ID, r.Total_Fare,u.trip_count,(r.Total_Fare / u.trip_count) AS avg_revenue_per_trip 
FROM final_revenue_data r jOIN user_trip_counts u ON r.User_ID = u.User_ID)
SELECT 
b.Bike_type as Bike_Type, ROUND(SUM(f.avg_revenue_per_trip),2) AS Total_Revenue FROM  final_trips_data t
JOIN fare_per_trip f ON t.User_ID = f.User_ID join final_bikes_data as b on b.bike_id = t.bike_id
GROUP BY  Bike_type ORDER BY Total_Revenue DESC; --- we can see that total revenue generation by standard is more than the electric.

--- which plan is more profitable.

WITH user_trip_counts AS (SELECT User_ID, COUNT(*) AS trip_count FROM final_trips_data GROUP BY User_ID),
fare_per_trip AS (SELECT r.User_ID, r.Total_Fare,u.trip_count,(r.Total_Fare / u.trip_count) AS avg_revenue_per_trip 
FROM final_revenue_data r jOIN user_trip_counts u ON r.User_ID = u.User_ID)
SELECT 
t.Ride_type as Ride_Type , ROUND(SUM(f.avg_revenue_per_trip),2) AS Total_Revenue FROM  final_trips_data t
JOIN fare_per_trip f ON t.User_ID = f.User_ID join final_bikes_data as b on b.bike_id = t.bike_id
GROUP BY  Ride_Type ORDER BY Total_Revenue DESC; --- casual riders are giving more revenue as people preffer causal type
